import Foundation

// 문제집과 풀이집의 머리말과 매크로다. 사용자의 `exam-problem-collection` 형식(§7.1, §7.2)을 그대로 따르고, 거기에 없는 것만 더했다.
// 더한 것은 일곱이다.
// - kotex: 사용자가 지은 묶음 이름(과제, 족보)은 한글일 수 있고, 영어로 옮겨 쓰기 전에 뽑은 문제도 한국어다. Tectonic은 XeTeX라서
//   kotex가 xetexko를 쓴다.
// - `\stem`: 지문을 소문제 앞에 한 번 둔다. 지문이 쓴 높이(`\stemroom`)를 다음 문제 칸에서 빼고, 반 쪽 문제 아래에서는 새 쪽을
//   연다. 그러지 않으면 지문 뒤의 half 두 개가 한 쪽에 들어가지 않아 다음 쪽으로 밀리고 쪽 나눔이 모두 어긋난다. 지문이 길어
//   남는 칸이 `\minprobheight`(반 쪽 칸의 절반)보다 작으면 그 문제는 남은 쪽을 다 쓰고, 남은 쪽도 그보다 작으면 다음 쪽에서
//   시작한다. 지문 높이를 그대로 빼면 칸 높이가 음수가 되어 다음 문제가 같은 자리에 겹쳐 찍힌다.
// - `\prob`의 칸은 높이가 정해진 minipage라서, 문제 글이 칸보다 길면 넘친 글 위에 다음 문제가 찍힌다. 글을 먼저 조판해
//   높이(`\probneed`)를 재고, 반 쪽 칸보다 길면 한 쪽을 주고, 그보다도 길면 칸을 글의 높이로 늘린다.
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
        % 묶음 더하기: \\problemset{HW 4}{HW 4}{} 다음에 \\prob[half|full]{HW 4}{번호}{배점 같은 표시}{문제 글}.
        % 지문: \\stem{HW 4}{지문 이름}{글}은 다음 문제 칸에서 그 높이를 뺀다.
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
        \newif\iffirstonpage \newif\iftitleonpage \newlength{\probheight} \newlength{\stemroom}
        \newlength{\minprobheight}\setlength{\minprobheight}{0.23\textheight}
        \newsavebox{\probbox} \newlength{\probneed}
        \NewDocumentCommand{\problemset}{m m m}{%
          \clearpage\markboth{#1}{#1}\addcontentsline{toc}{section}{#2}%
          {\Large\bfseries #2\par}%
          \if\relax\detokenize{#3}\relax\else\vspace{1mm}{\small\color{taggray}#3\par}\fi
          \vspace{2mm}{\color{rulegray}\hrule height 0.8pt}\vspace{4mm}%
          \global\firstonpagetrue\global\titleonpagetrue\global\stemroom=0pt}
        \NewDocumentCommand{\stem}{m m +m}{%
          \iffirstonpage\else\clearpage\global\firstonpagetrue\global\titleonpagefalse\fi
          \setbox0\vbox{\hsize\textwidth
            {\color{rulegray}\hrule height 0.4pt}\vspace{1.2mm}%
            {\bfseries #1 \,--\, #2}\par\vspace{2mm}{\problemleading #3\par}\vspace{3mm}}%
          \global\stemroom=\dimexpr\ht0+\dp0\relax
          \par\noindent\box0\par}
        \NewDocumentCommand{\probbody}{m m +m}{%
          {\color{rulegray}\hrule height 0.4pt}\vspace{1.2mm}
          {\bfseries #1}%
          \if\relax\detokenize{#2}\relax\else\quad{\color{taggray}#2}\fi
          \hfill{\small\color{taggray}Attempt\;$\square$\,$\square$\,$\square$}\par\vspace{2mm}
          {\problemleading #3\par}\vspace{3mm}{\color{rulegray!50}\hrule height 0.2pt}}
        \NewDocumentCommand{\prob}{O{full} m m +m}{%
          \def\tmpsize{#1}\def\tmphalf{half}%
          \setbox\probbox\vbox{\hsize\textwidth\noindent\begin{minipage}[t]{\textwidth}\probbody{#2}{#3}{#4}\end{minipage}}%
          \setlength{\probneed}{\dimexpr\ht\probbox+\dp\probbox\relax}%
          \ifdim\stemroom>0pt
            \ifdim\dimexpr\textheight-2\baselineskip-\stemroom\iftitleonpage-3.6\baselineskip\fi\relax<\minprobheight
              \clearpage\global\firstonpagetrue\global\titleonpagefalse\global\stemroom=0pt
            \else\ifx\tmpsize\tmphalf
              \ifdim\dimexpr0.465\textheight-\stemroom\iftitleonpage-1.9\baselineskip\fi\relax<\minprobheight
                \def\tmpsize{full}\fi
            \fi\fi
          \fi
          \ifx\tmpsize\tmphalf
            \ifdim\dimexpr0.465\textheight-\stemroom\iftitleonpage-1.9\baselineskip\fi\relax<\probneed
              \def\tmpsize{full}\fi
          \fi
          \ifx\tmpsize\tmphalf \setlength{\probheight}{0.465\textheight}%
          \else \iffirstonpage\else\clearpage\fi
            \setlength{\probheight}{\dimexpr\textheight-2\baselineskip\relax}\fi
          \iftitleonpage \ifx\tmpsize\tmphalf \addtolength{\probheight}{-1.9\baselineskip}%
            \else \addtolength{\probheight}{-3.6\baselineskip}\fi\fi
          \addtolength{\probheight}{-\stemroom}\global\stemroom=0pt
          \ifdim\probheight<\probneed \setlength{\probheight}{\probneed}\fi
          \addcontentsline{toc}{subsection}{#2}%
          \par\noindent\begin{minipage}[t][\probheight][t]{\textwidth}\probbody{#2}{#3}{#4}\end{minipage}\par
          \ifx\tmpsize\tmphalf
            \iffirstonpage\global\firstonpagefalse\vspace{2mm}%
            \else\clearpage\global\firstonpagetrue\global\titleonpagefalse\fi
          \else\clearpage\global\firstonpagetrue\global\titleonpagefalse\fi}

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
