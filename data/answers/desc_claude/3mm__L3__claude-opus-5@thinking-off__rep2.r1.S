/* void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)

   E = A*B   (ni x nk) * (nk x nj) -> (ni x nj)
   F = C*D   (nj x nm) * (nm x nl) -> (nj x nl)
   G = E*F   (ni x nj) * (nj x nl) -> (ni x nl)
*/

        .text
        .globl  mm3
        .type   mm3, @function

/* GEMM macro:
     computes  OUT[m x n] = LHS[m x k] * RHS[k x n]
   inputs:
     %rdi = m, %rsi = n, %rdx = k
     %r8  = LHS base, %r9 = RHS base, %r10 = OUT base
   clobbers: rax, rbx, rcx, rdx, r11, r12, r13, r14, r15, xmm/ymm
   NOTE: label prefix \name must start with a letter.
*/
.macro GEMM_KERNEL name
        /* byte strides */
        movq    %rsi, %r11
        shlq    $3, %r11            /* r11 = n*8  = RHS row stride = OUT row stride */
        movq    %rdx, %r12
        shlq    $3, %r12            /* r12 = k*8  = LHS row stride */

        xorq    %r13, %r13          /* i = 0 */
        movq    %r8,  %r14          /* LHS row ptr */
        movq    %r10, %r15          /* OUT row ptr */

        movq    %rsi, %rcx
        andq    $-4, %rcx           /* rcx = n & ~3  (vector tail boundary) */

\name\()_rowloop:
        cmpq    %rdi, %r13
        jge     \name\()_done

        /* ---- zero OUT row: r15[0 .. n-1] ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
\name\()_zv:
        cmpq    %rcx, %rax
        jge     \name\()_zvend
        vmovupd %ymm0, (%r15,%rax,8)
        addq    $4, %rax
        jmp     \name\()_zv
\name\()_zvend:
\name\()_zs:
        cmpq    %rsi, %rax
        jge     \name\()_zsend
        vmovsd  %xmm0, (%r15,%rax,8)
        incq    %rax
        jmp     \name\()_zs
\name\()_zsend:

        /* ---- for p in 0..k-1 : OUT_row += LHS[i][p] * RHS_row[p] ---- */
        xorq    %rbx, %rbx          /* p*8 = 0 */
        movq    %r9,  %rdx          /* RHS row ptr */
\name\()_ploop:
        cmpq    %r12, %rbx          /* compare p*8 with k*8 */
        jge     \name\()_pdone

        vbroadcastsd (%r14,%rbx), %ymm1     /* a = LHS[i][p] */

        xorq    %rax, %rax
\name\()_nv:
        cmpq    %rcx, %rax
        jge     \name\()_nvend
        vmovupd (%rdx,%rax,8), %ymm2
        vmovupd (%r15,%rax,8), %ymm3
        vfmadd231pd %ymm1, %ymm2, %ymm3
        vmovupd %ymm3, (%r15,%rax,8)
        addq    $4, %rax
        jmp     \name\()_nv
\name\()_nvend:
\name\()_ns:
        cmpq    %rsi, %rax
        jge     \name\()_nsend
        vmovsd  (%rdx,%rax,8), %xmm2
        vmovsd  (%r15,%rax,8), %xmm3
        vfmadd231sd %xmm1, %xmm2, %xmm3
        vmovsd  %xmm3, (%r15,%rax,8)
        incq    %rax
        jmp     \name\()_ns
\name\()_nsend:

        addq    %r11, %rdx          /* next RHS row */
        addq    $8, %rbx            /* p++ (in bytes) */
        jmp     \name\()_ploop
\name\()_pdone:

        addq    %r12, %r14          /* next LHS row */
        addq    %r11, %r15          /* next OUT row */
        incq    %r13
        jmp     \name\()_rowloop
\name\()_done:
        vzeroupper
.endm


mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $136, %rsp          /* 5 pushes + this keeps rsp 16-aligned */

        /* ---- stash all arguments into a local frame area ----
           incoming:
             rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
             16(%rbp)=A 24(%rbp)=B 32(%rbp)=F
             40(%rbp)=C 48(%rbp)=D 56(%rbp)=G
        */
        movq    %rdi, 0(%rsp)       /* ni */
        movq    %rsi, 8(%rsp)       /* nj */
        movq    %rdx, 16(%rsp)      /* nk */
        movq    %rcx, 24(%rsp)      /* nl */
        movq    %r8,  32(%rsp)      /* nm */
        movq    %r9,  40(%rsp)      /* E  */
        movq    16(%rbp), %rax
        movq    %rax, 48(%rsp)      /* A  */
        movq    24(%rbp), %rax
        movq    %rax, 56(%rsp)      /* B  */
        movq    32(%rbp), %rax
        movq    %rax, 64(%rsp)      /* F  */
        movq    40(%rbp), %rax
        movq    %rax, 72(%rsp)      /* C  */
        movq    48(%rbp), %rax
        movq    %rax, 80(%rsp)      /* D  */
        movq    56(%rbp), %rax
        movq    %rax, 88(%rsp)      /* G  */

/* ================= E = A * B   (ni x nk) * (nk x nj) ================= */
        movq    0(%rsp),  %rdi      /* m = ni */
        movq    8(%rsp),  %rsi      /* n = nj */
        movq    16(%rsp), %rdx      /* k = nk */
        movq    48(%rsp), %r8       /* LHS = A */
        movq    56(%rsp), %r9       /* RHS = B */
        movq    40(%rsp), %r10      /* OUT = E */
        GEMM_KERNEL gab

/* ================= F = C * D   (nj x nm) * (nm x nl) ================= */
        movq    8(%rsp),  %rdi      /* m = nj */
        movq    24(%rsp), %rsi      /* n = nl */
        movq    32(%rsp), %rdx      /* k = nm */
        movq    72(%rsp), %r8       /* LHS = C */
        movq    80(%rsp), %r9       /* RHS = D */
        movq    64(%rsp), %r10      /* OUT = F */
        GEMM_KERNEL gcd

/* ================= G = E * F   (ni x nj) * (nj x nl) ================= */
        movq    0(%rsp),  %rdi      /* m = ni */
        movq    24(%rsp), %rsi      /* n = nl */
        movq    8(%rsp),  %rdx      /* k = nj */
        movq    40(%rsp), %r8       /* LHS = E */
        movq    64(%rsp), %r9       /* RHS = F */
        movq    88(%rsp), %r10      /* OUT = G */
        GEMM_KERNEL gef

        addq    $136, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
