/* call-id: 793836 */
/*
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G)
 *
 *      E = A * B     (ni x nj) = (ni x nk) * (nk x nj)
 *      F = C * D     (nj x nl) = (nj x nm) * (nm x nl)
 *      G = E * F     (ni x nl) = (ni x nj) * (nj x nl)
 *
 *  Row-major storage, arrays do not overlap, every extent >= 1.
 *  x86-64 / System V, SSE2 + AVX + AVX2 only (no AVX-512, no FMA).
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 *  MATMUL <tag> :  OUT = X * Y   (row major)
 *
 *      %rdi = OUT  (m x n)      %rcx = m
 *      %rsi = X    (m x k)      %r8  = k
 *      %rdx = Y    (k x n)      %r9  = n
 *
 *  The column (j) direction is blocked 16 / 4 / 1 and the k loop is
 *  innermost, so accumulators stay in registers and each element of
 *  OUT is written exactly once (no pre-zeroing required).
 *
 *  Clobbers: rax rbx rcx rdx rsi rdi r8-r15, ymm0-ymm7, ymm15.
 * ------------------------------------------------------------------ */
        .macro  MATMUL tag
        testq   %rcx, %rcx
        jle     .Ldone\tag
        testq   %r9, %r9
        jle     .Ldone\tag
        testq   %r8, %r8
        jle     .Ldone\tag

        leaq    0(,%r9,8), %r11         /* byte stride of a Y/OUT row */
        movq    %rdi, %rax              /* pointer to current OUT row */

.Lrow\tag:                              /* ---------- i loop ------- */
        xorq    %r10, %r10              /* current j, in bytes       */
        movq    %r11, %rbx              /* bytes left in the row     */

.Lj16\tag:                              /* ---- 16 columns ---- */
        cmpq    $128, %rbx
        jl      .Lj4\tag
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r8,  %r12              /* k counter   */
        movq    %rsi, %r14              /* &X[i][0]    */
        leaq    (%rdx,%r10), %r13       /* &Y[0][j]    */
.Lk16\tag:
        vbroadcastsd (%r14), %ymm15
        vmulpd    (%r13), %ymm15, %ymm4
        vmulpd  32(%r13), %ymm15, %ymm5
        vmulpd  64(%r13), %ymm15, %ymm6
        vmulpd  96(%r13), %ymm15, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $8, %r14
        addq    %r11, %r13
        decq    %r12
        jnz     .Lk16\tag
        vmovupd %ymm0,    (%rax,%r10)
        vmovupd %ymm1,  32(%rax,%r10)
        vmovupd %ymm2,  64(%rax,%r10)
        vmovupd %ymm3,  96(%rax,%r10)
        addq    $128, %r10
        subq    $128, %rbx
        jmp     .Lj16\tag

.Lj4\tag:                               /* ---- 4 columns ---- */
        cmpq    $32, %rbx
        jl      .Lj1\tag
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8,  %r12
        movq    %rsi, %r14
        leaq    (%rdx,%r10), %r13
.Lk4\tag:
        vbroadcastsd (%r14), %ymm15
        vmulpd  (%r13), %ymm15, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %r14
        addq    %r11, %r13
        decq    %r12
        jnz     .Lk4\tag
        vmovupd %ymm0, (%rax,%r10)
        addq    $32, %r10
        subq    $32, %rbx
        jmp     .Lj4\tag

.Lj1\tag:                               /* ---- 1 column ---- */
        testq   %rbx, %rbx
        jle     .Lnext\tag
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r8,  %r12
        movq    %rsi, %r14
        leaq    (%rdx,%r10), %r13
.Lk1\tag:
        vmovsd  (%r14), %xmm15
        vmulsd  (%r13), %xmm15, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %r14
        addq    %r11, %r13
        decq    %r12
        jnz     .Lk1\tag
        vmovsd  %xmm0, (%rax,%r10)
        addq    $8, %r10
        subq    $8, %rbx
        jmp     .Lj1\tag

.Lnext\tag:
        addq    %r11, %rax              /* next OUT row */
        leaq    (%rsi,%r8,8), %rsi      /* next X   row */
        decq    %rcx
        jnz     .Lrow\tag
.Ldone\tag:
        .endm

/* ------------------------------------------------------------------ */

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $112, %rsp
/*  stack arguments (return address is at 160(%rsp) now):
 *      A 168, B 176, F 184, C 192, D 200, G 208
 */
        movq    %rdi,   0(%rsp)         /* ni */
        movq    %rsi,   8(%rsp)         /* nj */
        movq    %rdx,  16(%rsp)         /* nk */
        movq    %rcx,  24(%rsp)         /* nl */
        movq    %r8,   32(%rsp)         /* nm */
        movq    %r9,   40(%rsp)         /* E  */
        movq    168(%rsp), %rax
        movq    %rax,  48(%rsp)         /* A  */
        movq    176(%rsp), %rax
        movq    %rax,  56(%rsp)         /* B  */
        movq    184(%rsp), %rax
        movq    %rax,  64(%rsp)         /* F  */
        movq    192(%rsp), %rax
        movq    %rax,  72(%rsp)         /* C  */
        movq    200(%rsp), %rax
        movq    %rax,  80(%rsp)         /* D  */
        movq    208(%rsp), %rax
        movq    %rax,  88(%rsp)         /* G  */

/* ---- E = A * B : (ni x nk) * (nk x nj) ---- */
        movq    40(%rsp), %rdi          /* E  */
        movq    48(%rsp), %rsi          /* A  */
        movq    56(%rsp), %rdx          /* B  */
        movq     0(%rsp), %rcx          /* ni */
        movq    16(%rsp), %r8           /* nk */
        movq     8(%rsp), %r9           /* nj */
        MATMUL  _ab

/* ---- F = C * D : (nj x nm) * (nm x nl) ---- */
        movq    64(%rsp), %rdi          /* F  */
        movq    72(%rsp), %rsi          /* C  */
        movq    80(%rsp), %rdx          /* D  */
        movq     8(%rsp), %rcx          /* nj */
        movq    32(%rsp), %r8           /* nm */
        movq    24(%rsp), %r9           /* nl */
        MATMUL  _cd

/* ---- G = E * F : (ni x nj) * (nj x nl) ---- */
        movq    88(%rsp), %rdi          /* G  */
        movq    40(%rsp), %rsi          /* E  */
        movq    64(%rsp), %rdx          /* F  */
        movq     0(%rsp), %rcx          /* ni */
        movq     8(%rsp), %r8           /* nj */
        movq    24(%rsp), %r9           /* nl */
        MATMUL  _ef

        vzeroupper
        addq    $112, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
