require(dplyr)

## format deppkgs names
splitdeps <- function(x) {
  gsub("\n", " ", x) %>% strsplit(", ") %>% unlist() %>% gsub("\\(.*\\)", "", .) %>% gsub(" .*", "", .) %>% gsub(",", "", .)
}

## test the availability of url

testurl <- function(url) {
  #url <- "https://cran.r-project.org/src/contrib/Archive/invgamma/invgamma_1.1.tar.gz"
  status <- system2("curl", args = c("--head", "--fail", url), stdout = "/dev/null", stderr = "/dev/null")
  return(ifelse( status == 0, TRUE, FALSE))
}

generateurl <- function(x) {
  x <- as.data.frame(t(x))
  pkg <- x$Package
  ver <- x$Version
  biocver <- x$biocver
  # cran Archive
  url <- paste0("https://cran.r-project.org/src/contrib/Archive/", pkg, "/", pkg, "_", ver, ".tar.gz")
  if (testurl(url)) {
    return(url) 
  }
  
  # cran
  url <- paste0("https://cran.r-project.org/src/contrib/", pkg, "_", ver, ".tar.gz")
  if (testurl(url)) {
    return(url) 
  }
  
  # Bioconductor src
  url <- paste0("https://mghp.osn.xsede.org/bir190004-bucket01/archive.bioconductor.org%2Fpackages%2F", biocver, "%2Fbioc%2Fsrc%2Fcontrib%2F", pkg, "_", ver, ".tar.gz")
  if (testurl(url)) {
    return(url) 
  }
  
  # Bioconductor data
  url <- paste0("https://mghp.osn.xsede.org/bir190004-bucket01/archive.bioconductor.org%2Fpackages%2F", biocver, "%2Fdata%2Fannotation%2Fsrc%2Fcontrib%2F", pkg, "_", ver, ".tar.gz")
  if (testurl(url)) {
    return(url) 
  }
  
  # Bioconductor Archive src
  url <- paste0("https://mghp.osn.xsede.org/bir190004-bucket01/archive.bioconductor.org%2Fpackages%2F", biocver, "%2Fbioc%2Fsrc%2Fcontrib%2FArchive%2F", pkg, "%2F", pkg, "_", ver, ".tar.gz")
  if (testurl(url)) {
    return(url) 
  }  
  
  return(NA)
}

allpkg <- as.data.frame(installed.packages())
#inspkg <- rio::import("../R4.1.2_pkgs.xlsx", head = FALSE)
#allpkg <- rio::import("../allpkgs.xlsx")
bases <- c("base", "compiler", "datasets", "graphics", "grDevices", "grid", "methods", 
           #"pak",
           "parallel", "splines", "stats", "stats4", "tcltk", "tools", "utils")
inspkg <- allpkg[ -which(allpkg$Package %in% bases), ]


deplist <- sapply(paste0(allpkg$Imports, ", ", allpkg$Depends, ", ", allpkg$LinkingTo), splitdeps)
names(deplist) <- allpkg$Package

## generate the ordered vector
deporder <- c("R", NA, bases)
for (pkg in inspkg$Package) {
  if (sum( is.na(deplist[[pkg]]))>0 ) {
    if (! pkg %in% deporder) {
      deporder <- c(deporder, pkg)
    }
    
  } else if (pkg %in% deporder) {
    cidx <- match(pkg, deporder)
    for (deps in deplist[[pkg]]) {
      if (deps %in% deporder) {
        didx <- match(deps, deporder)
        if ((didx - 1) > cidx) {
          deporder <- c(deporder[1:(cidx-1)], deps,  pkg, deporder[(cidx+1):(didx-1)], deporder[(didx+1):length(deporder)])
        } else if ( (didx - cidx) == 1) {
          deporder <- c(deporder[1:(cidx-1)], deps,  pkg, deporder[(didx+1):length(deporder)])
        }
      } else if (!is.na(deps)) {
        deporder <- c( deporder[1:(cidx-1)], deps, pkg, deporder[(cidx+1):length(deporder)])
      }
      cidx <- match(pkg, deporder)
    }
  } else {
    for (deps in deplist[[pkg]]) {
      if (!deps %in% deporder) {
        deporder <- c(deporder, deps)
      }
    }
    deporder <- c(deporder, pkg)
  }
}

# order the vector
deporder <- na.omit(deporder)
deporder <- unique(deporder)
old_deporder <- c("base")
while ( ! all(old_deporder == deporder)) {
  old_deporder <- deporder
  for (pkg in deporder) {
    cidx <- match(pkg, deporder)
    for (deps in deplist[[pkg]]) {
      if (! deps %in% deporder) {
        next
      }
      didx <- match(deps, deporder)
      if ((didx - 1) > cidx) {
        deporder <- c(deporder[1:(cidx-1)], deps,  pkg, deporder[(cidx+1):(didx-1)], deporder[(didx+1):length(deporder)])
      } else if ( (didx - cidx) == 1) {
        deporder <- c(deporder[1:(cidx-1)], deps,  pkg, deporder[(didx+1):length(deporder)])
      }
      cidx <- match(pkg, deporder)
    }
  }
}

rownames(inspkg) <- inspkg$Package
inspkg <- inspkg[deporder[(length(bases)+3):length(deporder)], c('Package', 'Version')]
inspkg$biocver <- inspkg %>% filter( Package %in% c("BiocVersion")) %>% select(Version) %>% gsub("(\\d+\\.\\d+).*", "\\1", .)
orderedurls <- apply(inspkg, 1, generateurl)

notfoundpkg <- orderedurls[is.na(orderedurls)]

cat(names(notfoundpkg))

sink("installpkg.sh")
for (pkg in orderedurls[!is.na(orderedurls)]) {
  cat(paste0("curl -o pkg.tar.gz '", pkg, "' && R CMD INSTALL pkg.tar.gz\n"))
}
sink()
  
sink("installpkg.R")
for (pkg in orderedurls[!is.na(orderedurls)]) {
  cat(paste0('install.packages("', pkg, '", repos = NULL, type="source")\n'))
}
sink()
