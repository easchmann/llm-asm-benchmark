/*
 * double dot(long n, const double *x, const double *y);
 *
 * Computes  s = sum_{i=0}^{n-1} x[i]*y[i]   (n >= 1)
 *
 * System V AMD64:  %rdi = n, %rsi = x, %rdx = y,  result in %xmm0
 * GNU assembler, AT&T syntax, x86-64 Linux.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        # ---- vector accumulators -------------------------------------
        vxorpd  %ymm8,  %ymm8,  %ymm8              # acc0
        vxorpd  %ymm9,  %ymm9,  %ymm9              # acc1
        vxorpd  %ymm10, %ymm10, %ymm10             # acc2
        vxorpd  %ymm11, %ymm11, %ymm11             # acc3
        # ---- accumulator for the scalar tail (kept separate!) -------
        vxorpd  %xmm12, %xmm12, %xmm12

        # rcx = n / 16   (number of 16-element blocks)
        # r8  = n % 16   (number of remaining elements)
        movq    %rdi, %rcx
        shrq    $4, %rcx
        movq    %rdi, %r8
        andq    $15, %r8

        testq   %rcx, %rcx
        je      .Ltail4

        .p2align 4
        # ---- main loop: 16 doubles (128 bytes) per iteration --------
.Lblock:
        vmovupd (%rsi),             %ymm0
        vmovupd 32(%rsi),           %ymm1
        vmovupd 64(%rsi),           %ymm2
        vmovupd 96(%rsi),           %ymm3

        vmulpd  (%rdx),             %ymm0, %ymm0
        vaddpd  %ymm0, %ymm8,  %ymm8
        vmulpd  32(%rdx),           %ymm1, %ymm1
        vaddpd  %ymm1, %ymm9,  %ymm9
        vmulpd  64(%rdx),           %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10
        vmulpd  96(%rdx),           %ymm3, %ymm3
        vaddpd  %ymm3, %ymm11, %ymm11

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jne     .Lblock

        # ---- tail: 4 doubles at a time -----------------------------
.Ltail4:
        cmpq    $4, %r8
        jb      .Ltail1
        vmovupd (%rsi), %ymm0
        vmulpd  (%rdx), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm8, %ymm8
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %r8
        jmp     .Ltail4

        # ---- tail: 1 double at a time (0..3 elements) --------------
.Ltail1:
        testq   %r8, %r8
        je      .Lreduce
.Lscalar:
        vmovsd  (%rsi), %xmm0
        vmulsd  (%rdx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm12, %xmm12
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jne     .Lscalar

        # ---- horizontal reduction ----------------------------------
.Lreduce:
        vaddpd  %ymm9,  %ymm8,  %ymm8               # acc0 + acc1
        vaddpd  %ymm11, %ymm10, %ymm10              # acc2 + acc3
        vaddpd  %ymm10, %ymm8,  %ymm8               # 4 partial sums
        vextractf128 $1, %ymm8, %xmm9               # [p2,p3]
        vaddpd  %xmm9,  %xmm8,  %xmm8               # [p0+p2, p1+p3]
        vunpckhpd %xmm8, %xmm8, %xmm9               # [p1+p3, p1+p3]
        vaddsd  %xmm12, %xmm8, %xmm8                # + scalar tail
        vaddsd  %xmm9,  %xmm8, %xmm0                # final sum -> %xmm0

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
