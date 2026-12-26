/* call-id: 145359 */
/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A) */

        .text
        .globl  mvt
        .type   mvt, @function

/* Register allocation:
   rdi = n
   rsi = x1
   rdx = x2
   rcx = y_1
   r8  = y_2
   r9  = A
*/

mvt:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r10              /* r10 = n */
        movq    %r9,  %r11              /* r11 = row pointer = &A[i*n] */
        xorq    %r12, %r12              /* r12 = i */

        /* byte length of a row */
        movq    %r10, %r13
        shlq    $3, %r13                /* r13 = n*8 */

        vzeroupper

.Lrow_loop:
        /* ---- per-row setup ---- */
        /* acc for dot product x1[i] */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        /* broadcast s = y_2[i] */
        vbroadcastsd    (%r8,%r12,8), %ymm4

        xorq    %rax, %rax              /* j = 0 */

        /* main unrolled-by-16 loop */
        movq    %r10, %rbx
        andq    $-16, %rbx              /* rbx = n & ~15 */
        testq   %rbx, %rbx
        jz      .Ltail4_init

.Lj16:
        /* load A[i][j .. j+15] */
        vmovupd (%r11,%rax,8),    %ymm8
        vmovupd 32(%r11,%rax,8),  %ymm9
        vmovupd 64(%r11,%rax,8),  %ymm10
        vmovupd 96(%r11,%rax,8),  %ymm11

        /* x1 dot product: acc += A * y_1 */
        vmovupd (%rcx,%rax,8),    %ymm12
        vmovupd 32(%rcx,%rax,8),  %ymm13
        vmovupd 64(%rcx,%rax,8),  %ymm14
        vmovupd 96(%rcx,%rax,8),  %ymm15

        vmulpd  %ymm12, %ymm8,  %ymm12
        vmulpd  %ymm13, %ymm9,  %ymm13
        vmulpd  %ymm14, %ymm10, %ymm14
        vmulpd  %ymm15, %ymm11, %ymm15

        vaddpd  %ymm12, %ymm0, %ymm0
        vaddpd  %ymm13, %ymm1, %ymm1
        vaddpd  %ymm14, %ymm2, %ymm2
        vaddpd  %ymm15, %ymm3, %ymm3

        /* x2 axpy: x2[j] += s * A[i][j] */
        vmulpd  %ymm4, %ymm8,  %ymm8
        vmulpd  %ymm4, %ymm9,  %ymm9
        vmulpd  %ymm4, %ymm10, %ymm10
        vmulpd  %ymm4, %ymm11, %ymm11

        vmovupd (%rdx,%rax,8),    %ymm12
        vmovupd 32(%rdx,%rax,8),  %ymm13
        vmovupd 64(%rdx,%rax,8),  %ymm14
        vmovupd 96(%rdx,%rax,8),  %ymm15

        vaddpd  %ymm8,  %ymm12, %ymm12
        vaddpd  %ymm9,  %ymm13, %ymm13
        vaddpd  %ymm10, %ymm14, %ymm14
        vaddpd  %ymm11, %ymm15, %ymm15

        vmovupd %ymm12, (%rdx,%rax,8)
        vmovupd %ymm13, 32(%rdx,%rax,8)
        vmovupd %ymm14, 64(%rdx,%rax,8)
        vmovupd %ymm15, 96(%rdx,%rax,8)

        addq    $16, %rax
        cmpq    %rbx, %rax
        jb      .Lj16

.Ltail4_init:
        /* loop over remaining groups of 4 */
        movq    %r10, %rbx
        andq    $-4, %rbx               /* rbx = n & ~3 */
        cmpq    %rbx, %rax
        jae     .Ltail1_init

.Lj4:
        vmovupd (%r11,%rax,8),  %ymm8
        vmovupd (%rcx,%rax,8),  %ymm12
        vmulpd  %ymm12, %ymm8, %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0

        vmulpd  %ymm4, %ymm8, %ymm8
        vmovupd (%rdx,%rax,8),  %ymm13
        vaddpd  %ymm8, %ymm13, %ymm13
        vmovupd %ymm13, (%rdx,%rax,8)

        addq    $4, %rax
        cmpq    %rbx, %rax
        jb      .Lj4

.Ltail1_init:
        /* horizontal reduce ymm0..ymm3 into xmm0 scalar */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0     /* xmm0[0] = partial dot */

        /* scalar s in xmm4 low lane already (broadcast) */

        cmpq    %r10, %rax
        jae     .Lrow_store

.Lj1:
        vmovsd  (%r11,%rax,8), %xmm8
        vmovsd  (%rcx,%rax,8), %xmm12
        vmulsd  %xmm12, %xmm8, %xmm12
        vaddsd  %xmm12, %xmm0, %xmm0

        vmulsd  %xmm4, %xmm8, %xmm8
        vmovsd  (%rdx,%rax,8), %xmm13
        vaddsd  %xmm8, %xmm13, %xmm13
        vmovsd  %xmm13, (%rdx,%rax,8)

        incq    %rax
        cmpq    %r10, %rax
        jb      .Lj1

.Lrow_store:
        /* x1[i] += dot */
        vmovsd  (%rsi,%r12,8), %xmm6
        vaddsd  %xmm0, %xmm6, %xmm6
        vmovsd  %xmm6, (%rsi,%r12,8)

        addq    %r13, %r11              /* next row of A */
        incq    %r12
        cmpq    %r10, %r12
        jb      .Lrow_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Ldone:
        ret

        .size   mvt, .-mvt
        .section        .note.GNU-stack,"",@progbits
