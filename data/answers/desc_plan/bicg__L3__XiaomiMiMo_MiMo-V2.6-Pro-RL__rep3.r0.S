/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   A : n x m, row-major, A[i][j] == A[i*m + j]
 *   q[i] = sum_{j=0..m-1} A[i][j] * p[j]      (A   * p)
 *   s[j] = sum_{i=0..n-1} A[i][j] * r[i]      (A^T * r)
 *
 * x86-64 System V, GNU assembler, AT&T syntax.
 * Uses SSE2/AVX/AVX2-class instructions (VEX forms), no AVX-512, no calls.
 *
 * Register map
 *   rdi = m,  rsi = n                      (constant)
 *   rdx = A row pointer (pass 1) / A column-block pointer (pass 2)
 *   rcx = s pointer (pass 2)
 *   r8  = q pointer (pass 1) / r row pointer (pass 2)
 *   r9  = p base (pass 1) / columns left (pass 2)
 *   r10 = r base,  r11 = row counter,  rax = index/pointer
 *   rbx = scratch (callee-saved: saved at entry, restored at the end)
 *
 * Pass 1 sweeps rows of A (unit stride) and computes q.
 * Pass 2 sweeps column blocks of 32 (then 16/8/4/2/1) of A and computes s,
 * keeping the per-column accumulators in registers, so that every column is
 * accumulated in exactly the scalar order i = 0 .. n-1 and written once.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r, the 7th argument          */
        pushq   %rbx                    /* only callee-saved register   */

        /***************************************************************
         * Pass 1:  q[i] = sum_j A[i][j] * p[j],  i = 0 .. n-1
         ***************************************************************/
        movq    %rsi, %r11              /* rows left = n                */

        .p2align 4
.Lrow:
        movq    %rdi, %rbx
        andq    $-32, %rbx              /* full = m & ~31               */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        xorq    %rax, %rax              /* j = 0                        */

        .p2align 4
.Lrow32:
        cmpq    %rbx, %rax
        jae     .Lrow_tail

        vmovupd   0(%rdx,%rax,8), %ymm10
        vmulpd    0(%r9,%rax,8), %ymm10, %ymm10
        vaddpd    %ymm10, %ymm0, %ymm0

        vmovupd  32(%rdx,%rax,8), %ymm10
        vmulpd   32(%r9,%rax,8), %ymm10, %ymm10
        vaddpd   %ymm10, %ymm1, %ymm1

        vmovupd  64(%rdx,%rax,8), %ymm10
        vmulpd   64(%r9,%rax,8), %ymm10, %ymm10
        vaddpd   %ymm10, %ymm2, %ymm2

        vmovupd  96(%rdx,%rax,8), %ymm10
        vmulpd   96(%r9,%rax,8), %ymm10, %ymm10
        vaddpd   %ymm10, %ymm3, %ymm3

        vmovupd 128(%rdx,%rax,8), %ymm10
        vmulpd  128(%r9,%rax,8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4

        vmovupd 160(%rdx,%rax,8), %ymm10
        vmulpd  160(%r9,%rax,8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5

        vmovupd 192(%rdx,%rax,8), %ymm10
        vmulpd  192(%r9,%rax,8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6

        vmovupd 224(%rdx,%rax,8), %ymm10
        vmulpd  224(%r9,%rax,8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm7, %ymm7

        addq    $32, %rax
        jmp     .Lrow32

        /* ---- tail of the row: rem = m - j columns, 0 .. 31 ---- */
.Lrow_tail:
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %xmm14, %xmm14, %xmm14
        vxorpd  %xmm15, %xmm15, %xmm15

        movq    %rdi, %rbx
        subq    %rax, %rbx              /* rem = m - j                  */

        .p2align 4
.Ltail8:
        cmpq    $8, %rbx
        jb      .Ltail4
        vmovupd   0(%rdx,%rax,8), %ymm11
        vmulpd    0(%r9,%rax,8), %ymm11, %ymm11
        vaddpd    %ymm11, %ymm8, %ymm8
        vmovupd  32(%rdx,%rax,8), %ymm11
        vmulpd   32(%r9,%rax,8), %ymm11, %ymm11
        vaddpd   %ymm11, %ymm9, %ymm9
        addq    $8, %rax
        subq    $8, %rbx
        jmp     .Ltail8

.Ltail4:
        cmpq    $4, %rbx
        jb      .Ltail2
        vmovupd   0(%rdx,%rax,8), %ymm11
        vmulpd    0(%r9,%rax,8), %ymm11, %ymm11
        vaddpd    %ymm11, %ymm8, %ymm8
        addq    $4, %rax
        subq    $4, %rbx

.Ltail2:
        cmpq    $2, %rbx
        jb      .Ltail1
        vmovupd   0(%rdx,%rax,8), %xmm13
        vmulpd    0(%r9,%rax,8), %xmm13, %xmm13
        vaddpd    %xmm13, %xmm14, %xmm14
        addq    $2, %rax
        subq    $2, %rbx

.Ltail1:
        testq   %rbx, %rbx
        jz      .Lreduce
        vmovsd    (%rdx,%rax,8), %xmm13
        vmulsd    (%r9,%rax,8), %xmm13, %xmm13
        vaddsd    %xmm13, %xmm15, %xmm15

.Lreduce:
        vaddpd       %ymm9, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm13
        vaddpd       %xmm13, %xmm8, %xmm8
        vaddpd       %xmm14, %xmm8, %xmm8
        vpermilpd    $1, %xmm8, %xmm13
        vaddsd       %xmm13, %xmm8, %xmm8
        vaddsd       %xmm15, %xmm8, %xmm8
        vmovsd       %xmm8, (%r8)

        leaq    (%rdx,%rdi,8), %rdx     /* next row of A (stride 8*m)   */
        addq    $8, %r8                 /* next q[i]                    */
        decq    %r11
        jnz     .Lrow

        /***************************************************************
         * Pass 2:  s[j] = sum_i A[i][j] * r[i],  j = 0 .. m-1
         * Column blocks, accumulators in registers, s written once.
         ***************************************************************/
        movq    %rdi, %r9               /* columns left = m             */

        .p2align 4
.Lblk32:
        cmpq    $32, %r9
        jb      .Lblk16

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        movq    %rdx, %rax              /* A row pointer                */
        movq    %r10, %r8               /* r pointer                    */
        movq    %rsi, %r11              /* rows left = n                */

        .p2align 4
.Lblk32_rows:
        vbroadcastsd (%r8), %ymm12

        vmovupd   0(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm0, %ymm0

        vmovupd  32(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm1, %ymm1

        vmovupd  64(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm2, %ymm2

        vmovupd  96(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm3, %ymm3

        vmovupd 128(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm4, %ymm4

        vmovupd 160(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm5, %ymm5

        vmovupd 192(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm6, %ymm6

        vmovupd 224(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm7, %ymm7

        leaq    (%rax,%rdi,8), %rax     /* next row (stride 8*m)        */
        addq    $8, %r8                 /* next r[i]                    */
        decq    %r11
        jnz     .Lblk32_rows

        vmovupd %ymm0,   0(%rcx)
        vmovupd %ymm1,  32(%rcx)
        vmovupd %ymm2,  64(%rcx)
        vmovupd %ymm3,  96(%rcx)
        vmovupd %ymm4, 128(%rcx)
        vmovupd %ymm5, 160(%rcx)
        vmovupd %ymm6, 192(%rcx)
        vmovupd %ymm7, 224(%rcx)

        addq    $256, %rdx              /* A block base moves on        */
        addq    $256, %rcx              /* s block base moves on        */
        subq    $32, %r9
        jmp     .Lblk32

        /* ---- remaining column blocks: 16 / 8 / 4 / 2 / 1 ---- */
.Lblk16:
        cmpq    $16, %r9
        jb      .Lblk8

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rdx, %rax
        movq    %r10, %r8
        movq    %rsi, %r11

        .p2align 4
.Lblk16_rows:
        vbroadcastsd (%r8), %ymm12
        vmovupd   0(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm0, %ymm0
        vmovupd  32(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm1, %ymm1
        vmovupd  64(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm2, %ymm2
        vmovupd  96(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm3, %ymm3
        leaq    (%rax,%rdi,8), %rax
        addq    $8, %r8
        decq    %r11
        jnz     .Lblk16_rows

        vmovupd %ymm0,  0(%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)
        addq    $128, %rdx
        addq    $128, %rcx
        subq    $16, %r9

.Lblk8:
        cmpq    $8, %r9
        jb      .Lblk4

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rdx, %rax
        movq    %r10, %r8
        movq    %rsi, %r11

        .p2align 4
.Lblk8_rows:
        vbroadcastsd (%r8), %ymm12
        vmovupd   0(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm0, %ymm0
        vmovupd  32(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm1, %ymm1
        leaq    (%rax,%rdi,8), %rax
        addq    $8, %r8
        decq    %r11
        jnz     .Lblk8_rows

        vmovupd %ymm0,  0(%rcx)
        vmovupd %ymm1, 32(%rcx)
        addq    $64, %rdx
        addq    $64, %rcx
        subq    $8, %r9

.Lblk4:
        cmpq    $4, %r9
        jb      .Lblk2

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rdx, %rax
        movq    %r10, %r8
        movq    %rsi, %r11

        .p2align 4
.Lblk4_rows:
        vbroadcastsd (%r8), %ymm12
        vmovupd   0(%rax), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm0, %ymm0
        leaq    (%rax,%rdi,8), %rax
        addq    $8, %r8
        decq    %r11
        jnz     .Lblk4_rows

        vmovupd %ymm0, 0(%rcx)
        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %r9

.Lblk2:
        cmpq    $2, %r9
        jb      .Lblk1

        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rdx, %rax
        movq    %r10, %r8
        movq    %rsi, %r11

        .p2align 4
.Lblk2_rows:
        vmovddup (%r8), %xmm12           /* [r[i], r[i]]                 */
        vmovupd   0(%rax), %xmm13
        vmulpd   %xmm12, %xmm13, %xmm13
        vaddpd   %xmm13, %xmm0, %xmm0
        leaq    (%rax,%rdi,8), %rax
        addq    $8, %r8
        decq    %r11
        jnz     .Lblk2_rows

        vmovupd %xmm0, 0(%rcx)
        addq    $16, %rdx
        addq    $16, %rcx
        subq    $2, %r9

.Lblk1:
        testq   %r9, %r9
        jz      .Ldone

        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rdx, %rax
        movq    %r10, %r8
        movq    %rsi, %r11

        .p2align 4
.Lblk1_rows:
        vmovsd    (%rax), %xmm13
        vmulsd    (%r8), %xmm13, %xmm13
        vaddsd    %xmm13, %xmm0, %xmm0
        leaq    (%rax,%rdi,8), %rax
        addq    $8, %r8
        decq    %r11
        jnz     .Lblk1_rows

        vmovsd  %xmm0, 0(%rcx)

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
