/*
 *  void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *  A : m x m row-major, unit lower triangular; only A[k][i] with k > i is used.
 *  B : m x n row-major, read and overwritten.
 *
 *  for i = 0 .. m-1 (increasing):
 *      for j = 0 .. n-1:
 *          B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 *  Since rows are processed with increasing i and only rows k > i are read
 *  (still untouched), the sum can be accumulated in place into row i of B and
 *  scaled by alpha afterwards.  Per element the floating point operation
 *  sequence is identical to the scalar reference:
 *      s = B[i][j];  for k: s += A[k][i]*B[k][j];  B[i][j] = alpha*s;
 *
 *  System V AMD64 ABI (integer and FP arguments use separate register files):
 *      m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx
 *  No calls, AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* r14 = m                      */
        movq    %rsi, %r15              /* r15 = n                      */
        movq    %rdx, %r12              /* r12 = A                      */
        movq    %rcx, %r13              /* r13 = B                      */

        testq   %r14, %r14
        jle     .Ldone
        testq   %r15, %r15
        jle     .Ldone

        /* ymm15 = [alpha, alpha, alpha, alpha]  (plain AVX) */
        vmovddup    %xmm0, %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        movq    %r15, %r11
        salq    $3, %r11                /* r11 = 8*n : stride of a B row  */
        movq    %r14, %r10
        salq    $3, %r10                /* r10 = 8*m : stride of an A col */

        xorq    %rbx, %rbx              /* rbx = i */

        .p2align 4
.Lrow:
        /* rdi = &B[i][0] = B + i*(8n) */
        movq    %rbx, %rdi
        imulq   %r11, %rdi
        addq    %r13, %rdi

        /* rcx = &A[i][i] = A + i*(8m) + i*8 */
        movq    %rbx, %rcx
        imulq   %r10, %rcx
        leaq    (%r12, %rbx, 8), %rax
        leaq    (%rax, %rcx), %rcx

        /* rdx = number of k terms = m - i - 1 */
        movq    %r14, %rdx
        subq    %rbx, %rdx
        decq    %rdx
        jle     .Lscale                 /* last row: no k terms */

        addq    %r10, %rcx              /* rcx = &A[i+1][i]               */
        leaq    (%rdi, %r11), %rax      /* rax = &B[i+1][0]               */

        .p2align 4
.Lk:
        vbroadcastsd (%rcx), %ymm10     /* ymm10 = A[k][i] x4             */
        movq    %rdi, %r8               /* dst = &B[i][0]                 */
        movq    %rax, %r9               /* src = &B[k][0]                 */
        movq    %r15, %rsi              /* remaining columns              */

        /* ---- B[i][j] += A[k][i] * B[k][j] : 16 doubles/step ---- */
        .p2align 4
.Lj16:
        cmpq    $16, %rsi
        jl      .Lj4
        vmovupd (%r8),              %ymm0
        vmovupd 32(%r8),            %ymm2
        vmovupd 64(%r8),            %ymm4
        vmovupd 96(%r8),            %ymm6
        vmulpd  (%r9),   %ymm10,    %ymm1
        vmulpd  32(%r9), %ymm10,    %ymm3
        vmulpd  64(%r9), %ymm10,    %ymm5
        vmulpd  96(%r9), %ymm10,    %ymm7
        vaddpd  %ymm1,   %ymm0,     %ymm0
        vaddpd  %ymm3,   %ymm2,     %ymm2
        vaddpd  %ymm5,   %ymm4,     %ymm4
        vaddpd  %ymm7,   %ymm6,     %ymm6
        vmovupd %ymm0, (%r8)
        vmovupd %ymm2, 32(%r8)
        vmovupd %ymm4, 64(%r8)
        vmovupd %ymm6, 96(%r8)
        addq    $128, %r8
        addq    $128, %r9
        subq    $16, %rsi
        jmp     .Lj16

        /* ---- 4 doubles/step ---- */
        .p2align 4
.Lj4:
        cmpq    $4, %rsi
        jl      .Lj1
        vmovupd (%r8),          %ymm0
        vmulpd  (%r9), %ymm10,  %ymm1
        vaddpd  %ymm1, %ymm0,   %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rsi
        jmp     .Lj4

        /* ---- scalar tail ---- */
        .p2align 4
.Lj1:
        testq   %rsi, %rsi
        jz      .Lknext
.Lj1L:
        vmovsd  (%r8),          %xmm0
        vmovsd  (%r9),          %xmm1
        vmulsd  %xmm1, %xmm10,  %xmm1
        vaddsd  %xmm1, %xmm0,   %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rsi
        jnz     .Lj1L

.Lknext:
        addq    %r10, %rcx              /* next A[k][i]                   */
        addq    %r11, %rax              /* next B row                     */
        decq    %rdx
        jnz     .Lk

        /* ================= B[i][*] = alpha * B[i][*] ================= */
.Lscale:
        movq    %rdi, %r8
        movq    %r15, %rsi

        .p2align 4
.Ls16:
        cmpq    $16, %rsi
        jl      .Ls4
        vmovupd (%r8),          %ymm0
        vmovupd 32(%r8),        %ymm2
        vmovupd 64(%r8),        %ymm4
        vmovupd 96(%r8),        %ymm6
        vmulpd  %ymm15, %ymm0,  %ymm0
        vmulpd  %ymm15, %ymm2,  %ymm2
        vmulpd  %ymm15, %ymm4,  %ymm4
        vmulpd  %ymm15, %ymm6,  %ymm6
        vmovupd %ymm0, (%r8)
        vmovupd %ymm2, 32(%r8)
        vmovupd %ymm4, 64(%r8)
        vmovupd %ymm6, 96(%r8)
        addq    $128, %r8
        subq    $16, %rsi
        jmp     .Ls16

        .p2align 4
.Ls4:
        cmpq    $4, %rsi
        jl      .Ls1
        vmovupd (%r8),          %ymm0
        vmulpd  %ymm15, %ymm0,  %ymm0
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        subq    $4, %rsi
        jmp     .Ls4

        .p2align 4
.Ls1:
        testq   %rsi, %rsi
        jz      .Lrownext
.Ls1L:
        vmovsd  (%r8),          %xmm0
        vmulsd  %xmm15, %xmm0,  %xmm0
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %rsi
        jnz     .Ls1L

.Lrownext:
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
