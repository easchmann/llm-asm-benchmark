/*
 * mm3 — chained triple matrix multiply (row-major, double precision)
 *
 *   E = A * B      (ni x nj) = (ni x nk) * (nk x nj)
 *   F = C * D      (nj x nl) = (nj x nm) * (nm x nl)
 *   G = E * F      (ni x nl) = (ni x nj) * (nj x nl)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
 *          const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G)
 *
 * Register args : rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * Stack args    : 8(%rsp)=A 16=B 24=F 32=C 40=D 48=G   (at entry)
 *
 * Uses SSE2 / AVX / AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ==================================================================
 * MATMUL <tag> :  OUT[M x N] = LHS[M x K] * RHS[K x N]   (row-major)
 *
 *   %rdi = OUT   %rsi = LHS   %rdx = RHS
 *   %r8  = M     %r9  = N     %r10 = K
 *
 * Blocking: 2 rows x 4 columns per inner kernel, k unrolled by 2 so
 * that four independent FP accumulator chains hide add latency.
 * Ragged edges fall back to 2x1 / 1x4 / 1x1 kernels.
 *
 * Clobbers: rax rbx rcx rbp r11 r12 r13 r14 r15 and ymm0-ymm6.
 * ================================================================== */
.macro  MATMUL tag
        movq    %r9,  %r13
        shlq    $3,   %r13              /* N*8 = row stride of OUT, RHS */
        movq    %r10, %r14
        shlq    $3,   %r14              /* K*8 = row stride of LHS      */

        testq   %r8,  %r8
        jle     Ldone\tag
        testq   %r9,  %r9
        jle     Ldone\tag

        movq    %r8,  %r15              /* rows remaining  */
        movq    %rdi, %rbx              /* current OUT row */
        movq    %rsi, %rbp              /* current LHS row */

/* ------------------------- 2-row blocks ------------------------- */
Lirow\tag:
        cmpq    $2,   %r15
        jl      Lone\tag

        xorq    %rcx, %rcx              /* j = 0 */
Lj2\tag:
        movq    %r9,  %rax
        subq    %rcx, %rax
        cmpq    $4,   %rax
        jl      Lj2tail\tag

        vxorpd  %ymm0, %ymm0, %ymm0     /* row0, chain A */
        vxorpd  %ymm1, %ymm1, %ymm1     /* row1, chain A */
        vxorpd  %ymm5, %ymm5, %ymm5     /* row0, chain B */
        vxorpd  %ymm6, %ymm6, %ymm6     /* row1, chain B */

        leaq    (%rdx,%rcx,8), %r11     /* &RHS[0][j] */
        movq    %rbp, %r12              /* &LHS[i][0] */
        movq    %r10, %rax
        shrq    $1,   %rax              /* k/2 */
        je      Lk2rem\tag
        .p2align 4
Lk2\tag:
        vmovupd (%r11), %ymm2
        vbroadcastsd (%r12), %ymm3
        vbroadcastsd (%r12,%r14), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd (%r11,%r13), %ymm2
        vbroadcastsd 8(%r12), %ymm3
        vbroadcastsd 8(%r12,%r14), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm6, %ymm6

        addq    $16,  %r12
        leaq    (%r11,%r13,2), %r11
        decq    %rax
        jne     Lk2\tag
Lk2rem\tag:
        testq   $1,   %r10
        je      Lk2fin\tag
        vmovupd (%r11), %ymm2
        vbroadcastsd (%r12), %ymm3
        vbroadcastsd (%r12,%r14), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
Lk2fin\tag:
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm0, (%rbx,%rcx,8)
        leaq    (%rbx,%r13), %rax
        vmovupd %ymm1, (%rax,%rcx,8)
        addq    $4,   %rcx
        jmp     Lj2\tag

Lj2tail\tag:                            /* 2 rows x 1 column */
        cmpq    %r9,  %rcx
        jge     Lj2end\tag
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        leaq    (%rdx,%rcx,8), %r11
        movq    %rbp, %r12
        movq    %r10, %rax
Lk2t\tag:
        vmovsd  (%r11), %xmm2
        vmovsd  (%r12), %xmm3
        vmovsd  (%r12,%r14), %xmm4
        vmulsd  %xmm2, %xmm3, %xmm3
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm1, %xmm1
        addq    $8,   %r12
        addq    %r13, %r11
        decq    %rax
        jne     Lk2t\tag
        vmovsd  %xmm0, (%rbx,%rcx,8)
        leaq    (%rbx,%r13), %rax
        vmovsd  %xmm1, (%rax,%rcx,8)
        incq    %rcx
        jmp     Lj2tail\tag

Lj2end\tag:
        leaq    (%rbx,%r13,2), %rbx
        leaq    (%rbp,%r14,2), %rbp
        subq    $2,   %r15
        jmp     Lirow\tag

/* ----------------------- trailing single row ----------------------- */
Lone\tag:
        testq   %r15, %r15
        jle     Ldone\tag

        xorq    %rcx, %rcx
Lj1\tag:
        movq    %r9,  %rax
        subq    %rcx, %rax
        cmpq    $4,   %rax
        jl      Lj1tail\tag

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm5, %ymm5, %ymm5
        leaq    (%rdx,%rcx,8), %r11
        movq    %rbp, %r12
        movq    %r10, %rax
        shrq    $1,   %rax
        je      Lk1rem\tag
        .p2align 4
Lk1\tag:
        vmovupd (%r11), %ymm2
        vbroadcastsd (%r12), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd (%r11,%r13), %ymm2
        vbroadcastsd 8(%r12), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $16,  %r12
        leaq    (%r11,%r13,2), %r11
        decq    %rax
        jne     Lk1\tag
Lk1rem\tag:
        testq   $1,   %r10
        je      Lk1fin\tag
        vmovupd (%r11), %ymm2
        vbroadcastsd (%r12), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
Lk1fin\tag:
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%rcx,8)
        addq    $4,   %rcx
        jmp     Lj1\tag

Lj1tail\tag:                            /* 1 row x 1 column */
        cmpq    %r9,  %rcx
        jge     Ldone\tag
        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%rdx,%rcx,8), %r11
        movq    %rbp, %r12
        movq    %r10, %rax
Lk1t\tag:
        vmovsd  (%r11), %xmm2
        vmovsd  (%r12), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8,   %r12
        addq    %r13, %r11
        decq    %rax
        jne     Lk1t\tag
        vmovsd  %xmm0, (%rbx,%rcx,8)
        incq    %rcx
        jmp     Lj1tail\tag

Ldone\tag:
.endm

/* ================================================================== */
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72,  %rsp
        /* incoming stack args now sit 120 bytes higher:
         *   A = 128(%rsp)  B = 136  F = 144  C = 152  D = 160  G = 168 */

        movq    %rdi, 0(%rsp)           /* ni */
        movq    %rsi, 8(%rsp)           /* nj */
        movq    %rdx, 16(%rsp)          /* nk */
        movq    %rcx, 24(%rsp)          /* nl */
        movq    %r8,  32(%rsp)          /* nm */
        movq    %r9,  40(%rsp)          /* E  */

/* ---------------- E = A * B  :  (ni x nk)*(nk x nj) ---------------- */
        movq    40(%rsp),  %rdi         /* OUT = E */
        movq    128(%rsp), %rsi         /* LHS = A */
        movq    136(%rsp), %rdx         /* RHS = B */
        movq    0(%rsp),   %r8          /* M = ni  */
        movq    8(%rsp),   %r9          /* N = nj  */
        movq    16(%rsp),  %r10         /* K = nk  */
        MATMUL  _e

/* ---------------- F = C * D  :  (nj x nm)*(nm x nl) ---------------- */
        movq    144(%rsp), %rdi         /* OUT = F */
        movq    152(%rsp), %rsi         /* LHS = C */
        movq    160(%rsp), %rdx         /* RHS = D */
        movq    8(%rsp),   %r8          /* M = nj  */
        movq    24(%rsp),  %r9          /* N = nl  */
        movq    32(%rsp),  %r10         /* K = nm  */
        MATMUL  _f

/* ---------------- G = E * F  :  (ni x nj)*(nj x nl) ---------------- */
        movq    168(%rsp), %rdi         /* OUT = G */
        movq    40(%rsp),  %rsi         /* LHS = E */
        movq    144(%rsp), %rdx         /* RHS = F */
        movq    0(%rsp),   %r8          /* M = ni  */
        movq    24(%rsp),  %r9          /* N = nl  */
        movq    8(%rsp),   %r10         /* K = nj  */
        MATMUL  _g

        vzeroupper
        addq    $72,  %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
