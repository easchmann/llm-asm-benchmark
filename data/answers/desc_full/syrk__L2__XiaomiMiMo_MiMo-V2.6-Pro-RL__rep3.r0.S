/*
 * syrk:  C = alpha * A * A^T + beta * C   (lower triangle of C only)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C : n x n, row major
 * A : n x m, row major
 *
 * System V AMD64 ABI:  rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 *
 * Only entries C[i][j] with j <= i are written.
 *
 * Algorithm:   for i = 0..n-1
 *                 row i of C is scaled by beta
 *                 for j = 0..i
 *                    C[i][j] += alpha * (A[i] . A[j])   // contiguous dot product
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register allocation ----------------------------------------------
         * r12 = n            r13 = m           r10 = m*8 (A row stride, bytes)
         * r11 = n*8          rbp = &A[0][0]    r14 = &C[i][0] (running)
         * r15 = &A[i][0] (running)             rbx = i
         * rdi = &C[i][j]     rsi = &A[j][0]    rcx = end of current C row
         * rax,rdx,r8,r9 are scratch
         * ymm10 = [alpha]*4, ymm11 = [beta]*4
         * ---------------------------------------------------------------- */
        movq    %rdi, %r12              /* n                       */
        movq    %rsi, %r13              /* m                       */
        movq    %rdx, %r14              /* C                       */
        movq    %rcx, %r15              /* A                       */
        movq    %rcx, %rbp              /* A base                  */

        movq    %r13, %r10
        shlq    $3, %r10                /* r10 = m*8               */
        movq    %r12, %r11
        shlq    $3, %r11                /* r11 = n*8               */

        vbroadcastsd %xmm0, %ymm10      /* alpha                   */
        vbroadcastsd %xmm1, %ymm11      /* beta                    */

        xorl    %ebx, %ebx              /* i = 0                   */

.Li_loop:
        cmpq    %r12, %rbx
        jge     .Ldone

        /* ---- C[i][0 .. i] *= beta ------------------------------------- */
        leaq    1(%rbx), %rax           /* rax = i+1               */
        movq    %r14, %rdi              /* ptr = &C[i][0]          */
        movq    %rax, %r9
        shrq    $2, %r9                 /* q = (i+1)/4             */
        testq   %r9, %r9
        je      .Lscale_tail
.Lscale_vec:
        vmulpd  (%rdi), %ymm11, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %r9
        jne     .Lscale_vec
.Lscale_tail:
        movq    %rax, %r9
        andl    $3, %r9d
        testq   %r9, %r9
        je      .Lscale_done
.Lscale_scalar:
        vmulsd  (%rdi), %xmm11, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %r9
        jne     .Lscale_scalar
.Lscale_done:

        /* ---- j = 0 .. i : C[i][j] += alpha * (A[i] . A[j]) ------------- */
        movq    %r14, %rdi              /* Cij = &C[i][0]          */
        movq    %rbp, %rsi              /* Aj  = &A[0][0]          */
        leaq    8(%r14,%rbx,8), %rcx    /* end = &C[i][i+1]        */

.Lj_loop:
        movq    %rcx, %r9
        subq    %rdi, %r9               /* remaining bytes         */
        cmpq    $16, %r9
        jb      .Lj_one_chk

        /* ---------- two dot products (j) and (j+1) --------------------- */
        movq    %r15, %rax              /* p = &A[i][0]            */
        movq    %rsi, %rdx              /* p2 = &A[j][0]           */
        movq    %rsi, %r8
        addq    %r10, %r8               /* p3 = &A[j+1][0]         */

        vxorpd  %ymm0, %ymm0, %ymm0     /* acc1                    */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc2                    */
        vxorpd  %xmm2, %xmm2, %xmm2     /* tail acc1               */
        vxorpd  %xmm3, %xmm3, %xmm3     /* tail acc2               */

        movq    %r13, %r9
        shrq    $2, %r9                 /* chunks = m/4            */
        testq   %r9, %r9
        je      .Ldd_tail
.Ldd_vec:
        vmovupd (%rax), %ymm4           /* A[i][k..k+3]            */
        vmovupd (%rdx), %ymm5           /* A[j][k..k+3]            */
        vmovupd (%r8),  %ymm6           /* A[j+1][k..k+3]          */
        vmulpd  %ymm4, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        addq    $32, %rax
        addq    $32, %rdx
        addq    $32, %r8
        decq    %r9
        jne     .Ldd_vec
.Ldd_tail:
        movq    %r13, %r9
        andl    $3, %r9d                /* rem = m % 4             */
        testq   %r9, %r9
        je      .Ldd_sum
.Ldd_tail_loop:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm2
        vmulsd  (%r8),  %xmm4, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm3
        addq    $8, %rax
        addq    $8, %rdx
        addq    $8, %r8
        decq    %r9
        jne     .Ldd_tail_loop
.Ldd_sum:
        /* horizontal sum of the accumulators */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5     /* dot = A[i] . A[j]       */

        vextractf128 $1, %ymm1, %xmm6
        vaddpd  %xmm1, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm7
        vaddsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm3, %xmm7, %xmm7     /* dot = A[i] . A[j+1]     */

        /* C[i][j] = alpha*dot + C[i][j]  (C[i][j] already holds beta*C)   */
        vmulsd  %xmm10, %xmm5, %xmm5
        vaddsd  (%rdi), %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        vmulsd  %xmm10, %xmm7, %xmm7
        vaddsd  8(%rdi), %xmm7, %xmm7
        vmovsd  %xmm7, 8(%rdi)

        addq    $16, %rdi
        addq    %r10, %rsi
        addq    %r10, %rsi              /* two A rows              */
        jmp     .Lj_loop

        /* ---------- single dot product (j == i) ------------------------ */
.Lj_one_chk:
        testq   %r9, %r9
        jz      .Lj_done

        movq    %r15, %rax              /* p  = &A[i][0]           */
        movq    %rsi, %rdx              /* p2 = &A[j][0]           */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %xmm2, %xmm2, %xmm2

        movq    %r13, %r9
        shrq    $2, %r9
        testq   %r9, %r9
        je      .Lsd_tail
.Lsd_vec:
        vmovupd (%rax), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r9
        jne     .Lsd_vec
.Lsd_tail:
        movq    %r13, %r9
        andl    $3, %r9d
        testq   %r9, %r9
        je      .Lsd_sum
.Lsd_tail_loop:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm2
        addq    $8, %rax
        addq    $8, %rdx
        decq    %r9
        jne     .Lsd_tail_loop
.Lsd_sum:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm0, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5     /* dot = A[i] . A[i]       */

        vmulsd  %xmm10, %xmm5, %xmm5
        vaddsd  (%rdi), %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)

.Lj_done:
        addq    %r11, %r14              /* next C row              */
        addq    %r10, %r15              /* next A row              */
        incq    %rbx
        jmp     .Li_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
