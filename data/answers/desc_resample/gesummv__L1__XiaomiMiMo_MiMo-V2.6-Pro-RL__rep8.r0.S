        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /*
         * System V AMD64 ABI arguments:
         *   rdi = n
         *   xmm0 = alpha    xmm1 = beta
         *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
         *
         * Register allocation (no caller-saved regs are preserved,
         * and no callee-saved regs are used, so there is no frame):
         *   r8  = x base (constant)
         *   rdi = x_end      = x + 8*n
         *   r10 = vec_stop   = x + 8*(n & ~15)   (16 doubles / iteration)
         *   r11 = y_end      = y + 8*n
         *   rax = x pointer,  rsi = A pointer,  rdx = B pointer
         *   rcx = tmp pointer, r9 = y pointer
         *
         *   ymm0..ymm3 = dot(A row, x) partial sums (4 x 4 lanes)
         *   ymm4..ymm7 = dot(B row, x) partial sums (4 x 4 lanes)
         *   ymm8..ymm11= cached chunks of x
         *   ymm12      = load/scratch temp
         *   ymm13      = scalar tail accumulator for the A row
         *   ymm14      = scalar tail accumulator for the B row
         *   ymm15      = [alpha, beta] packed
         */

        vunpcklpd %xmm1, %xmm0, %xmm15          /* xmm15 = [alpha, beta] */

        leaq    (,%rdi,8), %rax                 /* byte stride of a row */
        leaq    (%r9,%rax), %r11                /* y_end  */
        leaq    (%r8,%rax), %rdi                /* x_end  */
        andq    $-128, %rax                     /* 8*(n & ~15) */
        leaq    (%r8,%rax), %r10                /* vec_stop = x + 8*(n&~15) */

        .p2align 4
.Lrow:
        vpxor   %ymm0,  %ymm0,  %ymm0
        vpxor   %ymm1,  %ymm1,  %ymm1
        vpxor   %ymm2,  %ymm2,  %ymm2
        vpxor   %ymm3,  %ymm3,  %ymm3
        vpxor   %ymm4,  %ymm4,  %ymm4
        vpxor   %ymm5,  %ymm5,  %ymm5
        vpxor   %ymm6,  %ymm6,  %ymm6
        vpxor   %ymm7,  %ymm7,  %ymm7
        vpxor   %ymm13, %ymm13, %ymm13          /* scalar tail sums */
        vpxor   %ymm14, %ymm14, %ymm14

        movq    %r8, %rax                       /* x[i][0] */
        cmpq    %r10, %rax
        je      .Ltail                          /* n < 16: everything is scalar */

        .p2align 4
.Lvec:
        vmovupd (%rax),     %ymm8               /* x chunks */
        vmovupd 32(%rax),   %ymm9
        vmovupd 64(%rax),   %ymm10
        vmovupd 96(%rax),   %ymm11

        vmovupd (%rsi),     %ymm12              /* A row */
        vmulpd  %ymm8,  %ymm12, %ymm12
        vaddpd  %ymm12, %ymm0,  %ymm0
        vmovupd 32(%rsi),   %ymm12
        vmulpd  %ymm9,  %ymm12, %ymm12
        vaddpd  %ymm12, %ymm1,  %ymm1
        vmovupd 64(%rsi),   %ymm12
        vmulpd  %ymm10, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm2,  %ymm2
        vmovupd 96(%rsi),   %ymm12
        vmulpd  %ymm11, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm3,  %ymm3

        vmovupd (%rdx),     %ymm12              /* B row */
        vmulpd  %ymm8,  %ymm12, %ymm12
        vaddpd  %ymm12, %ymm4,  %ymm4
        vmovupd 32(%rdx),   %ymm12
        vmulpd  %ymm9,  %ymm12, %ymm12
        vaddpd  %ymm12, %ymm5,  %ymm5
        vmovupd 64(%rdx),   %ymm12
        vmulpd  %ymm10, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm6,  %ymm6
        vmovupd 96(%rdx),   %ymm12
        vmulpd  %ymm11, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm7,  %ymm7

        addq    $128, %rax
        addq    $128, %rsi
        addq    $128, %rdx
        cmpq    %r10, %rax
        jne     .Lvec

        .p2align 4
.Ltail:                                         /* 0 .. 15 leftover elements */
        cmpq    %rdi, %rax
        je      .Lreduce
.Lsclr:
        vmovsd  (%rax), %xmm8                   /* x[j] */
        vmovsd  (%rsi), %xmm12                  /* A[i][j] */
        vmulsd  %xmm8, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm13, %xmm13
        vmovsd  (%rdx), %xmm12                  /* B[i][j] */
        vmulsd  %xmm8, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm14, %xmm14
        addq    $8, %rax
        addq    $8, %rsi
        addq    $8, %rdx
        cmpq    %rdi, %rax
        jne     .Lsclr

.Lreduce:
        /* horizontal sum of the A partial result -> xmm0[0] = tmp[i] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm12
        vaddpd  %xmm12, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm12
        vaddpd  %xmm12, %xmm0, %xmm0
        vaddsd  %xmm13, %xmm0, %xmm0

        /* horizontal sum of the B partial result -> xmm4[0] */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm12
        vaddpd  %xmm12, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm12
        vaddpd  %xmm12, %xmm4, %xmm4
        vaddsd  %xmm14, %xmm4, %xmm4

        vmovsd  %xmm0, (%rcx)                   /* tmp[i] = dot(A[i], x) */

        vunpcklpd %xmm4, %xmm0, %xmm0           /* xmm0 = [sumA, sumB] */
        vmulpd  %xmm15, %xmm0, %xmm0            /* [alpha*sumA, beta*sumB] */
        vpermilpd $1, %xmm0, %xmm12
        vaddpd  %xmm12, %xmm0, %xmm0            /* both lanes = result */
        vmovsd  %xmm0, (%r9)                    /* y[i] */

        addq    $8, %rcx
        addq    $8, %r9
        cmpq    %r11, %r9
        jb      .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section        .note.GNU-stack,"",@progbits
