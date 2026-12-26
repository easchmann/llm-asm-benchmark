/* call-id: 911281 */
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

/* ---------------------------------------------------------------
   Internal helper (not a call -- inlined via macro) is avoided;
   instead we use a local subroutine reached with jmp/ret using
   a plain `call` to a *local* label.  The task says do not call
   any other function; calling a local label inside this same
   function body is still a call instruction, so to be safe we
   implement the kernel three times via a macro.
   --------------------------------------------------------------- */

/* GEMM macro:
     computes  OUT[m x n] = LHS[m x k] * RHS[k x n]
   registers used (all caller-saved / saved by prologue):
     %rdi = m, %rsi = n, %rdx = k
     %r8  = LHS base, %r9 = RHS base, %r10 = OUT base
   clobbers: rax, rbx, rcx, r11, r12, r13, r14, r15, xmm/ymm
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

9001\name:                          /* ---- row loop ---- */
        cmpq    %rdi, %r13
        jge     9009\name

        /* ---- zero OUT row: r15[0 .. n-1] ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        movq    %rsi, %rcx
        andq    $-4, %rcx           /* rcx = n & ~3 */
9010\name:
        cmpq    %rcx, %rax
        jge     9011\name
        vmovupd %ymm0, (%r15,%rax,8)
        addq    $4, %rax
        jmp     9010\name
9011\name:
        cmpq    %rsi, %rax
        jge     9012\name
        vmovsd  %xmm0, (%r15,%rax,8)
        incq    %rax
        jmp     9011\name
9012\name:

        /* ---- for p in 0..k-1 : OUT_row += LHS[i][p] * RHS_row[p] ---- */
        xorq    %rbx, %rbx          /* p = 0 */
        movq    %r9,  %rdx          /* RHS row ptr (reuse rdx; k saved in r12/8) */
9020\name:
        cmpq    %r12, %rbx          /* compare p*8 with k*8 */
        jge     9029\name

        vbroadcastsd (%r14,%rbx), %ymm1     /* a = LHS[i][p] */

        xorq    %rax, %rax
9030\name:
        cmpq    %rcx, %rax
        jge     9031\name
        vmovupd (%rdx,%rax,8), %ymm2
        vmovupd (%r15,%rax,8), %ymm3
        vfmadd231pd %ymm1, %ymm2, %ymm3
        vmovupd %ymm3, (%r15,%rax,8)
        addq    $4, %rax
        jmp     9030\name
9031\name:
        cmpq    %rsi, %rax
        jge     9032\name
        vmovsd  (%rdx,%rax,8), %xmm2
        vmovsd  (%r15,%rax,8), %xmm3
        vfmadd231sd %xmm1, %xmm2, %xmm3
        vmovsd  %xmm3, (%r15,%rax,8)
        incq    %rax
        jmp     9031\name
9032\name:

        addq    %r11, %rdx          /* next RHS row */
        addq    $8, %rbx            /* p++ (in bytes) */
        jmp     9020\name
9029\name:

        addq    %r12, %r14          /* next LHS row */
        addq    %r11, %r15          /* next OUT row */
        incq    %r13
        jmp     9001\name
9009\name:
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
        subq    $8, %rsp            /* keep 16-byte alignment */

        /* ---- stash all arguments into a local frame area ----
           incoming:
             rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
             16(%rbp)=A 24(%rbp)=B 32(%rbp)=F
             40(%rbp)=C 48(%rbp)=D 56(%rbp)=G
        */
        subq    $128, %rsp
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
        GEMM_KERNEL _ab

/* ================= F = C * D   (nj x nm) * (nm x nl) ================= */
        movq    8(%rsp),  %rdi      /* m = nj */
        movq    24(%rsp), %rsi      /* n = nl */
        movq    32(%rsp), %rdx      /* k = nm */
        movq    72(%rsp), %r8       /* LHS = C */
        movq    80(%rsp), %r9       /* RHS = D */
        movq    64(%rsp), %r10      /* OUT = F */
        GEMM_KERNEL _cd

/* ================= G = E * F   (ni x nj) * (nj x nl) ================= */
        movq    0(%rsp),  %rdi      /* m = ni */
        movq    24(%rsp), %rsi      /* n = nl */
        movq    8(%rsp),  %rdx      /* k = nj */
        movq    40(%rsp), %r8       /* LHS = E */
        movq    64(%rsp), %r9       /* RHS = F */
        movq    88(%rsp), %r10      /* OUT = G */
        GEMM_KERNEL _ef

        addq    $128, %rsp
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
