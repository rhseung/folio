import Foundation

// 문제집과 풀이집의 머리말과 매크로다. 사용자의 `exam-problem-collection` 형식(§7.1, §7.2)을 그대로 따르고, 거기에 없는 것만 더했다.
// 더한 것은 여덟이다.
// - kotex: 사용자가 지은 묶음 이름(과제, 족보)은 한글일 수 있고, 영어로 옮겨 쓰기 전에 뽑은 문제도 한국어다. Tectonic은 XeTeX라서
//   kotex가 xetexko를 쓴다.
// - `\prob`의 칸은 높이가 정해진 minipage다. 크기는 문제마다 다르다. 쪽 높이의 비율(0.23 같은 수, 또는 quarter, third,
//   half)이거나 문제 글의 높이(fit)이거나 쪽의 남은 자리(full)다. 쪽에 쓴 높이(`\pageused`)를 직접 더해 가다가 다음 칸이
//   들어가지 않으면 새 쪽을 연다. TeX은 칸이 쪽에 들어가는지만 판단하고, 남은 자리(`\pagetotal`)는 앞의 칸이 쪽에 넘어간
//   뒤에야 맞아서 full과 지문 아래의 칸이 쓸 수 없다. 글을 먼저 조판해 높이(`\probneed`)를 재고, 칸이 그보다 작으면 글의
//   높이로 늘린다. 늘리지 않으면 넘친 글 위에 다음 문제가 찍힌다. 비율로 정한 칸에서 글을 빼고 남는 자리가
//   `\probreserve`(두세 줄)보다 작으면 자리를 더 준다. 수로 정한 칸은 그만큼 늘리고, 이름으로 정한 칸은 한 단계 큰 칸으로
//   바꾼다. 쓸 자리가 없는 칸은 fit과 다를 것이 없다.
//   문제 글 아래의 가는 선은 글이 끝나고 쓸 자리가 시작하는 곳이다. 쓸 자리가 없는 칸에서는 찍지 않는다(`\ifprobruled`).
//   찍으면 바로 아래에 붙는 다음 문제의 윗선과 나란히 두 줄이 된다.
// - 묶음의 제목(`\problemset`)과 지문(`\stem`)은 바로 찍지 않고 그 첫 문제가 올 때까지 들고 있다(`\titlebox`, `\stembox`).
//   제목이나 지문만 쪽 끝에 남고 문제가 다음 쪽으로 넘어가는 것을 막으려면 셋의 높이를 더해 한 번에 판단해야 한다. 그래서
//   묶음은 새 쪽에서 시작하지 않고, 앞 묶음의 쪽에 제목과 첫 문제가 들어가면 이어서 찍는다. 지문 바로 아래의 문제가 반 쪽
//   이상의 칸(half, 또는 0.465 이상의 수)이면 칸에서 지문의 높이(`\stemroom`)를 뺀다. 빼지 않으면 지문 뒤의 반 쪽 칸 둘이
//   한 쪽에 들어가지 않는다. 그보다 작은 칸은 빼지 않는다. 빼면 쓸 자리가 남지 않는다. 빼고 남는 칸이
//   `\minprobheight`나 글의 높이보다 작으면 그 문제는 쪽의 남은 자리를 다 쓴다. 지문 높이를 그대로 빼면 칸 높이가 음수가 되어
//   다음 문제가 같은 자리에 겹쳐 찍힌다. 칸을 다시 잴 때마다 지문을 다시 뺀다(`\probwantnow`). 새 쪽으로 넘긴 뒤에 빼지 않으면
//   지문과 반 쪽 둘이 한 쪽에 들지 않는다. 지문이 쪽을 거의 다 차지해 문제 글이 들어갈 자리도 없으면 지문만 찍고 문제는 다음
//   쪽에 둔다. 제목이 있는 쪽에서는 비율로 정한 칸을 제목만큼 같은 비율로 줄여서, 제목이 없는 쪽과 같은 수의 칸이 든다.
// - `\tfboxes`: 참·거짓 문제의 답 칸이다. 네모 둘 가운데 하나를 칠하면 되어서 쓸 자리를 두지 않는다.
// - `\sheetfigure`: 그림을 다시 그리지 않고 문제지 PDF의 칸을 잘라 넣는다. 칸은 쪽 크기의 비율이라 TeX이 쪽을 한 번 읽어 크기를
//   잰 뒤 trim으로 바꾼다. PDF를 그대로 넣으므로 그림은 벡터로 남는다.
// - `\artfigure`: Claude가 노트 그림 스타일로 다시 그린 그림(`ProblemArt`)을 PDF로 넣는다. 그림의 글자는 14px이라 1px을 1pt로
//   읽으면 본문(11pt)보다 크므로 0.8배로 줄인다.
// - `\problemleading`: 문제 글의 줄 간격과 문단 사이다. 틀의 원래 줄 간격은 여러 줄짜리 문제 글과 보기 목록이 빽빽하게 찍힌다.
//   문제집의 지문과 문제, 풀이집의 회색 상자가 같은 값을 써서 같은 글이 두 권에서 같게 찍힌다. 칸의 높이를 재는 `\baselineskip`은
//   틀의 값 그대로 두려고 글을 싼 그룹 안에서만 바꾼다. 문단을 그룹 안에서 닫아야(`\par`) 그 줄 간격으로 조판된다.
// - 칸 머리의 이름표: `\prob`와 `\sol`은 묶음 이름과 번호를 따로 받지 않고 이름표 하나를 받는다. 노트의 정리는 이름만 찍어서
//   꼴이 둘이고, 채점 요청도 같은 글을 써야 해서 Swift가 만든다(`ProblemCollection.problemLabel`).
enum ProblemCollectionTeX {
    static let problemsSubtitle = "Problem Collection for Exam Review"  // strings: data, 문제집 PDF의 표지
    static let solutionsSubtitle = "Solutions to the Problem Collection"  // strings: data, 풀이집 PDF의 표지
    static let noSolution = #"{\color{taggray}No answer or solution on file.}"#  // strings: data, 풀이집 PDF의 글

    // 참·거짓의 정답 값은 앱의 데이터(`Problem.trueFalseOptions`)라 한국어다. 풀이집의 글은 영어이므로 옮겨 쓴다.
    static func trueFalse(_ answer: String) -> String {
        switch answer {
        case Problem.trueFalseOptions[0]: "True"  // strings: data, 풀이집 PDF의 글
        case Problem.trueFalseOptions[1]: "False"  // strings: data, 풀이집 PDF의 글
        default: answer
        }
    }

    static let trueFalseBoxes = #"\tfboxes"#  // strings: data, LaTeX 명령

    static func solutionPage(_ page: Int) -> String {
        #"{\color{taggray}See page \#(page) of the solution document.}"#  // strings: data, 풀이집 PDF의 글
    }

    static func problemSet(_ title: String) -> String {
        let t = ProblemCollection.escaped(title)
        return "\\problemset{\(t)}{\(t)}{}"
    }

    // 그림 칸은 Claude가 어림한 것이라 가장자리의 글자나 선을 자르기 쉬워서, 앱이 그릴 때처럼 여백을 더한다.
    static func figure(_ sheet: String, _ region: ProblemRegion) -> String {
        let r = region.padded(by: figureMargin)
        let n = [r.x, r.y, r.width, r.height].map { String(format: "%.4f", $0) }  // strings: data, TeX 숫자
        return "\\sheetfigure{\(sheet)}{\(r.page)}{\(n[0])}{\(n[1])}{\(n[2])}{\(n[3])}"
    }

    static let figureMargin = 0.01

    static func art(_ file: String) -> String { "\\artfigure{\(file)}" }

    static func cover(title: String, subtitle: String, line: String?) -> String {
        var lines = [  // strings: data, LaTeX 표지
            #"\thispagestyle{empty}"#,
            #"\begin{center}"#,
            #"  {\LARGE\bfseries \#(title)}\par\vspace{2mm}"#,
            #"  {\Large \#(subtitle)}\par\vspace{2mm}"#,
        ]
        if let line { lines.append(#"  {\small \#(line)}\par\vspace{1mm}"#) }
        lines += [  // strings: data, LaTeX 표지
            #"  {\small\color{taggray}Last updated: \today}"#,
            #"\end{center}"#,
            #"\vspace{4mm}"#,
            #"{\color{rulegray}\hrule height 0.8pt}"#,
            #"\vspace{4mm}"#,
            #"\tableofcontents"#,
            #"\clearpage"#,
        ]
        return lines.joined(separator: "\n") + "\n\n"
    }

    static func problems(course: String, cover: String) -> String {
        header(how: problemsHow) + common(course: course, kind: "Problem Collection", packages: "") + problemsMacros
            + toc + "\n\\begin{document}\n\n" + cover
    }

    static func solutions(course: String, cover: String) -> String {
        header(how: solutionsHow) + common(course: course, kind: "Solutions", packages: ",needspace") + solutionsMacros
            + toc + "\n\\begin{document}\n\n" + cover
    }

    private static func header(how: String) -> String {
        // strings: data, LaTeX 머리 주석
        """
        % Folio가 고른 문제로 만든 파일이다. 다시 만들면 바뀌므로 손으로 고치려면 다른 이름으로 저장한다.
        % 빌드: tectonic 또는 xelatex 두 번(목차 쪽 번호). 그림은 같은 폴더의 다시 그린 그림(art-*.pdf)이거나, 문제지 PDF(sheet-*.pdf)에서 잘라 온다.
        \(how)

        """
    }

    private static let problemsHow = """
        % 묶음 더하기: \\problemset{HW 4}{HW 4}{} 다음에 \\prob[fit|quarter|third|half|full]{HW 4}{번호}{배점 같은 표시}{문제 글}.
        % 크기 자리에 0.23 같은 수를 쓰면 칸이 쪽 높이의 그 비율이 된다.
        % 지문: \\stem{HW 4}{지문 이름}{글}은 그 첫 문제와 같은 쪽에 둔다. 묶음은 앞 묶음의 쪽에 자리가 있으면 이어서 찍는다.
        """  // strings: data, LaTeX 머리 주석

    private static let solutionsHow = """
        % 묶음 더하기: \\problemset{HW 4}{HW 4}{} 다음에 \\sol{HW 4}{번호}{표시}{문제 글}{\\answer{답} \\method{1}[방법] 풀이}.
        """  // strings: data, LaTeX 머리 주석

    private static func common(course: String, kind: String, packages: String) -> String {
        // strings: data, LaTeX 머리말
        #"""
        \documentclass[11pt,a4paper]{article}
        \usepackage[a4paper,top=16mm,bottom=16mm,left=18mm,right=18mm,
                    headheight=14pt,headsep=6mm,footskip=8mm]{geometry}
        \usepackage{amsmath,amssymb,amsthm,mathtools,enumitem,xcolor,fancyhdr,xparse,graphicx\#(packages)}
        \usepackage{kotex}
        \usepackage{hyperref}
        \hypersetup{colorlinks=true,linkcolor=black,urlcolor=black}
        \definecolor{rulegray}{gray}{0.55}\definecolor{taggray}{gray}{0.35}\definecolor{stmtbg}{gray}{0.95}
        \setlength{\parindent}{0pt}
        \pagestyle{fancy}\fancyhf{}
        \fancyhead[L]{\small\color{taggray}\#(course) \,--\, \#(kind)}
        \fancyhead[R]{\small\color{taggray}\leftmark}
        \fancyfoot[C]{\small\thepage}\renewcommand{\headrulewidth}{0.3pt}

        \newsavebox{\sheetpage}\newlength{\sheetw}\newlength{\sheeth}\newlength{\sheetcut}
        \NewDocumentCommand{\sheetfigure}{m m m m m m}{%
          \sbox{\sheetpage}{\includegraphics[page=#2]{#1}}%
          \setlength{\sheetw}{\wd\sheetpage}\setlength{\sheeth}{\ht\sheetpage}%
          \setlength{\sheetcut}{#5\sheetw}\ifdim\sheetcut>\linewidth\setlength{\sheetcut}{\linewidth}\fi
          \edef\sheetnext{\noexpand\includegraphics[page=#2,clip,width=\the\sheetcut,height=0.3\textheight,keepaspectratio,
            trim={\the\dimexpr#3\sheetw\relax} {\the\dimexpr\sheeth-#4\sheeth-#6\sheeth\relax}
                 {\the\dimexpr\sheetw-#3\sheetw-#5\sheetw\relax} {\the\dimexpr#4\sheeth\relax}]{#1}}%
          \par\vspace{1mm}{\centering\sheetnext\par}\vspace{1mm}}
        \newcommand{\problemleading}{\linespread{1.2}\selectfont\setlength{\parskip}{1mm}}
        \newlength{\artw}
        \NewDocumentCommand{\artfigure}{m}{%
          \sbox{\sheetpage}{\includegraphics{#1}}%
          \setlength{\artw}{0.8\wd\sheetpage}\ifdim\artw>\linewidth\setlength{\artw}{\linewidth}\fi
          \par\vspace{1mm}{\centering\includegraphics[width=\artw,height=0.35\textheight,keepaspectratio]{#1}\par}\vspace{1mm}}

        """#
    }

    private static let problemsMacros = #"""
        \setlist{nosep,leftmargin=*}
        \newif\iftitleonpage \newif\ifprobnamed \newif\ifprobstarted \newif\ifprobruled \newif\ifstemcharged
        \newlength{\probheight} \newlength{\stemroom} \newlength{\titleroom} \newlength{\pageused} \newlength{\pagelimit}
        \newlength{\probgap}\setlength{\probgap}{2mm}
        \newlength{\titlegap}\setlength{\titlegap}{6mm}
        \newlength{\minprobheight}\setlength{\minprobheight}{0.23\textheight}
        \newsavebox{\probbox} \newsavebox{\stembox} \newsavebox{\titlebox}
        \newlength{\probneed} \newlength{\probfloor} \newlength{\probahead}
        \newlength{\probreserve}\setlength{\probreserve}{0.06\textheight}
        \newcommand{\newprobpage}{\clearpage\global\pageused=0pt\global\titleonpagefalse}
        \newcommand{\setprobwant}[1]{%
          \setlength{\probheight}{\dimexpr#1\textheight\iftitleonpage-#1\dimexpr4.1\baselineskip\relax\fi\relax}}
        \NewDocumentCommand{\problemset}{m m m}{%
          \ifprobstarted\else\clearpage\global\probstartedtrue\global\pageused=0pt\fi
          \gdef\titlemark{\markboth{#1}{#1}\addcontentsline{toc}{section}{#2}}%
          \global\setbox\titlebox\vbox{\hsize\textwidth
            {\Large\bfseries #2\par}%
            \if\relax\detokenize{#3}\relax\else\vspace{1mm}{\small\color{taggray}#3\par}\fi
            \vspace{2mm}{\color{rulegray}\hrule height 0.8pt}\vspace{4mm}}%
          \global\titleroom=\dimexpr\ht\titlebox+\dp\titlebox\relax}
        \NewDocumentCommand{\stem}{m m +m}{%
          \global\setbox\stembox\vbox{\hsize\textwidth
            \ifvoid\stembox\else\unvbox\stembox\fi
            {\color{rulegray}\hrule height 0.4pt}\vspace{1.2mm}%
            {\bfseries #1 \,--\, #2}\par\vspace{2mm}{\problemleading #3\par}\vspace{3mm}}%
          \global\stemroom=\dimexpr\ht\stembox+\dp\stembox\relax}
        \NewDocumentCommand{\probbody}{m m +m}{%
          {\color{rulegray}\hrule height 0.4pt}\vspace{1.2mm}
          {\bfseries #1}%
          \if\relax\detokenize{#2}\relax\else\quad{\color{taggray}#2}\fi
          \hfill{\small\color{taggray}Attempt\;$\square$\,$\square$\,$\square$}\par\vspace{2mm}
          {\problemleading #3\par}\vspace{3mm}\ifprobruled{\color{rulegray!50}\hrule height 0.2pt}\fi}
        \newcommand{\tfboxes}{\par\vspace{1mm}{$\square$\;True\qquad$\square$\;False}\par}
        \newcommand{\probaheadnow}{%
          \setlength{\pagelimit}{\dimexpr\textheight-2\baselineskip\relax}%
          \setlength{\probahead}{\dimexpr\titleroom+\stemroom\relax}%
          \ifdim\titleroom>0pt \global\titleonpagetrue
            \ifdim\pageused>0pt \addtolength{\probahead}{\titlegap}\fi\fi}
        \newcommand{\probflushahead}{%
          \ifdim\titleroom>0pt
            \par\ifdim\pageused>0pt \vspace{\titlegap}\global\advance\pageused by \titlegap\fi
            \titlemark\global\let\titlemark\relax\unvbox\titlebox
            \global\advance\pageused by \titleroom \global\titleroom=0pt
          \fi
          \ifdim\stemroom>0pt
            \par\noindent\box\stembox\par
            \global\advance\pageused by \stemroom \global\stemroom=0pt
          \fi}
        \newcommand{\probwantfor}{%
          \setlength{\probheight}{\probneed}\probnamedfalse
          \ifx\tmpsize\tmpfit \probnamedtrue\fi
          \ifx\tmpsize\tmpfull \probnamedtrue\fi
          \ifx\tmpsize\tmpquarter \probnamedtrue\setprobwant{0.22}%
            \ifdim\probheight<\dimexpr\probneed+\probreserve\relax \let\tmpsize\tmpthird\fi\fi
          \ifx\tmpsize\tmpthird \probnamedtrue\setprobwant{0.30}%
            \ifdim\probheight<\dimexpr\probneed+\probreserve\relax \let\tmpsize\tmphalf\fi\fi
          \ifx\tmpsize\tmphalf \probnamedtrue\setprobwant{0.465}%
            \ifdim\probheight<\dimexpr\probneed+\probreserve\relax \let\tmpsize\tmpfull\fi\fi
          \ifprobnamed\else \setprobwant{\tmpsize}%
            \ifdim\probheight<\dimexpr\probneed+\probreserve\relax
              \setlength{\probheight}{\dimexpr\probneed+\probreserve\relax}\fi\fi
          \ifdim\probheight<\probneed \setlength{\probheight}{\probneed}\fi}
        \newcommand{\probcap}{%
          \ifdim\probheight>\pagelimit \setlength{\probheight}{\pagelimit}%
            \ifdim\probheight<\probneed \setlength{\probheight}{\probneed}\fi\fi}
        \newcommand{\probrest}{%
          \ifdim\dimexpr\pagelimit-\pageused-\probahead\relax<\probfloor
            \probflushahead\newprobpage\probaheadnow\fi
          \setlength{\probheight}{\dimexpr\pagelimit-\pageused-\probahead\relax}%
          \ifdim\probheight<\probneed \setlength{\probheight}{\probneed}\fi}
        \newcommand{\probwantnow}{%
          \probwantfor
          \ifdim\stemroom>0pt
            \stemchargedfalse
            \ifx\tmpsize\tmphalf \stemchargedtrue\fi
            \ifprobnamed\else\ifdim\tmpsize\textheight<0.465\textheight\else \stemchargedtrue\fi\fi
            \ifstemcharged
              \addtolength{\probheight}{-\stemroom}%
              \ifdim\probheight<\probfloor \let\tmpsize\tmpfull\fi
            \fi
          \fi}
        \newcommand{\probplace}{%
          \setlength{\probfloor}{\minprobheight}\ifdim\probneed>\probfloor \setlength{\probfloor}{\probneed}\fi
          \probaheadnow\probwantnow
          \ifx\tmpsize\tmpfull\else
            \probcap
            \ifdim\pageused>0pt
              \ifdim\dimexpr\pageused+\probahead+\probheight\relax>\pagelimit
                \newprobpage\probaheadnow\probwantnow\probcap\fi
            \fi
          \fi
          \ifx\tmpsize\tmpfull
            \ifdim\pageused>0pt \newprobpage\probaheadnow\fi
            \probrest
          \else
            \ifdim\dimexpr\pageused+\probahead+\probheight\relax>\pagelimit
              \ifdim\dimexpr\pagelimit-\pageused-\probahead\relax<\probneed
                \probflushahead\newprobpage\probaheadnow\probwantnow\probcap
              \else \setlength{\probheight}{\dimexpr\pagelimit-\pageused-\probahead\relax}\fi
            \fi
          \fi}
        \NewDocumentCommand{\prob}{O{full} m m +m}{%
          \def\tmpsize{#1}\def\tmpfit{fit}\def\tmpquarter{quarter}\def\tmpthird{third}\def\tmphalf{half}\def\tmpfull{full}%
          \probruledtrue
          \setbox\probbox\vbox{\hsize\textwidth\noindent\begin{minipage}[t]{\textwidth}\probbody{#2}{#3}{#4}\end{minipage}}%
          \setlength{\probneed}{\dimexpr\ht\probbox+\dp\probbox\relax}%
          \probplace\probflushahead
          \ifdim\dimexpr\probheight-\probneed\relax<5mm \probruledfalse\fi
          \addcontentsline{toc}{subsection}{#2}%
          \par\noindent\begin{minipage}[t][\probheight][t]{\textwidth}\probbody{#2}{#3}{#4}\end{minipage}\par
          \vspace{\probgap}%
          \global\advance\pageused by \dimexpr\probheight+\probgap+1pt\relax}

        """#  // strings: data, LaTeX 매크로

    // 풀이는 한국어라 줄 간격을 넓힌다. 틀의 원래 줄 간격은 영어 풀이에 맞춘 값이어서 한글 문단이 빽빽하게 찍힌다. 회색 상자의 문제
    // 글은 영어라 그보다 좁은 문제집의 줄 간격(`\problemleading`)으로 찍는다. `\Needspace`의 줄 수는 넓어진 줄 높이에 맞춰 줄였다.
    // "Solution" 머리 앞뒤의 `\nobreak`는 머리나 그 위의 줄만 쪽 끝에 남고 풀이용 그림이 다음 쪽으로 넘어가는 것을 막는다.
    private static let solutionsMacros = #"""
        \linespread{1.3}
        \setlength{\parskip}{2.4mm}
        \setlist{nosep,leftmargin=*,topsep=1mm,itemsep=1.4mm}
        \newcommand{\qedsym}{\hfill$\blacksquare$}
        \NewDocumentCommand{\problemset}{m m m}{%
          \clearpage\markboth{#1}{#1}\addcontentsline{toc}{section}{#2}%
          {\Large\bfseries #2 \,--\, Solutions\par}%
          \if\relax\detokenize{#3}\relax\else\vspace{1mm}{\small\color{taggray}#3\par}\fi
          \vspace{2mm}{\color{rulegray}\hrule height 0.8pt}\vspace{3mm}}
        \NewDocumentCommand{\solstem}{m m +m}{%
          \par\addvspace{6mm}\Needspace{6\baselineskip}%
          \noindent\colorbox{stmtbg}{\parbox{\dimexpr\textwidth-2\fboxsep\relax}{%
            \problemleading{\bfseries #1 \,--\, #2}\par #3}}\par}
        \NewDocumentCommand{\sol}{m m +m +m}{%
          \par\addvspace{6mm}\Needspace{11\baselineskip}%
          \addcontentsline{toc}{subsection}{#1}%
          \noindent\colorbox{stmtbg}{\parbox{\dimexpr\textwidth-2\fboxsep\relax}{%
            \problemleading{\bfseries #1}%
            \if\relax\detokenize{#2}\relax\else\quad{\color{taggray}#2}\fi\par #3}}\par
          \vspace{1mm}#4\par}
        \NewDocumentCommand{\answer}{+m}{\par{\bfseries Answer.}\ #1\par}
        \NewDocumentCommand{\method}{m o}{%
          \par\addvspace{3mm}\Needspace{4\baselineskip}%
          {\color{rulegray!60}\hrule height 0.3pt}\nobreak\vspace{1.2mm}%
          {\bfseries Solution #1}\IfValueT{#2}{\ \ {\color{taggray}(#2)}}\par\nobreak}

        """#  // strings: data, LaTeX 매크로

    private static let toc = #"""
        \makeatletter
        \renewcommand{\l@section}[2]{\vspace{2mm}\noindent{\bfseries #1}\hfill{\bfseries #2}\par}
        \renewcommand{\l@subsection}[2]{\noindent\hspace*{6mm}#1\dotfill #2\par}
        \makeatother

        """#  // strings: data, LaTeX 목차 모양
}
