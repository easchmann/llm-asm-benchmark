/*
 *  void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y);
 *
 *  Computes  y = alpha * A * x + beta * B * x
 *  with A and B stored row-major (n x n).  tmp[] is used as scratch for A*x.
 *
 *  System V AMD64 ABI argument locations:
 *      rdi = n
 *      xmm0 = alpha, xmm1 = beta
 *      rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 *  Registers used:
 *      rdi = 8*n  (number of bytes in one matrix row / vector slice)
 *      rax = pointer just past the end of the rows (tmp + 8*n)
 *      rcx = running pointer into tmp (also marks current row)
 *      rsi = running pointer into the current row of A
 *      rdx = running pointer into the current row of B
 *      r8  = base of x, r10 = running pointer into x
 *      r9  = running pointer into y
 *      r11 = bytes of the current row still left to process
 *      xmm8 = alpha, xmm9 = beta
 *      ymm0..ymm3 = accumulators for A*x of the current row
 *      ymm4..ymm7 = accumulators for B*x of the current row
 *      xmm12/xmm13 = scalar tail accumulators for A*x / B*x
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 5
gesummv:
        vmovapd %xmm0, %xmm8                /* xmm8 = alpha */
        vmovapd %xmm1, %xmm9                /* xmm9 = beta  */

        testq   %rdi, %rdi
        jle     .Ldone

        shlq    $3, %rdi                    /* rdi = 8*n = bytes per row    */
        leaq    (%rcx,%rdi), %rax           /* rax = end of the row loop    */

        .p2align 4
.Lrow:
        cmpq    %rax, %rcx
        jae     .Ldone                      /* all rows done                */

        movq    %rdi, %r11                  /* bytes left in this row       */
        movq    %r8,  %r10                  /* x pointer restarts each row  */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm12, %xmm12, %xmm12
        vxorpd  %xmm13, %xmm13, %xmm13

        .p2align 4
.Lmain:                                     /* 16 doubles per iteration     */
        cmpq    $128, %r11
        jl      .Ltail

        /* ---- chunk 0 (offset 0) ---- */
        vmovupd (%r10),      %ymm8
        vmovupd (%rsi),      %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0
        vmovupd (%rdx),      %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4

        /* ---- chunk 1 (offset 32) ---- */
        vmovupd 32(%r10),    %ymm8
        vmovupd 32(%rsi),    %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd 32(%rdx),    %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5

        /* ---- chunk 2 (offset 64) ---- */
        vmovupd 64(%r10),    %ymm8
        vmovupd 64(%rsi),    %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm2, %ymm2
        vmovupd 64(%rdx),    %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6

        /* ---- chunk 3 (offset 96) ---- */
        vmovupd 96(%r10),    %ymm8
        vmovupd 96(%rsi),    %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3
        vmovupd 96(%rdx),    %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm7, %ymm7

        addq    $128, %r10
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $128, %r11
        jmp     .Lmain

        .p2align 4
.Ltail:                                     /* 4 doubles per iteration      */
        cmpq    $32, %r11
        jl      .Lscalar

        vmovupd (%r10),       %ymm8
        vmovupd (%rsi),       %ymm9
        vmulpd  %ymm8, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0
        vmovupd (%rdx),       %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4

        addq    $32, %r10
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $32, %r11
        jmp     .Ltail

        .p2align 4
.Lscalar:                                   /* at most 3 elements left      */
        testq   %r11, %r11
        jz      .Lreduce

        vmovsd  (%r10), %xmm14
        vmovsd  (%rsi), %xmm15
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm12, %xmm12
        vmovsd  (%rdx), %xmm15
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm13, %xmm13

        addq    $8, %r10
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $8, %r11
        jmp     .Lscalar

.Lreduce:
        /* horizontal reduction of the A accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0          /* 4 partial sums              */

        /* horizontal reduction of the B accumulators */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4          /* 4 partial sums              */

        vextractf128 $1, %ymm0, %xmm14
        vaddpd  %xmm14, %xmm0, %xmm0
        vextractf128 $1, %ymm4, %xmm15
        vaddpd  %xmm15, %xmm4, %xmm4

        vshufpd $1, %xmm0, %xmm0, %xmm14
        vaddsd  %xmm14, %xmm0, %xmm0
        vshufpd $1, %xmm4, %xmm4, %xmm15
        vaddsd  %xmm15, %xmm4, %xmm4

        vaddsd  %xmm12, %xmm0, %xmm0         /* dotA = sum_j A[i,j]*x[j]    */
        vaddsd  %xmm13, %xmm4, %xmm4         /* dotB = sum_j B[i,j]*x[j]    */

        /* tmp[i] = dotA ;  y[i] = alpha*dotA + beta*dotB */
        vmovsd  %xmm0, (%rcx)
        vmulsd  %xmm8, %xmm0, %xmm0          /* alpha * dotA                */
        vmulsd  %xmm9, %xmm4, %xmm4          /* beta  * dotB                */
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)

        /* next row */
        addq    $8, %rcx
        addq    $8, %r9
        addq    %rdi, %rsi                    /* A += n                      */
        addq    %rdi, %rdx                    /* B += n                      */
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv
