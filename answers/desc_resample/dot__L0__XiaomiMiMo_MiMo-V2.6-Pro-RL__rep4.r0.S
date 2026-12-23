/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 *
 * s = 0.0; for (i = 0; i < n; ++i) s += x[i] * y[i];
 *
 * Hot loop: 256-bit packed FMA with four independent accumulators
 *           (AVX + FMA3), leftovers handled bit-exactly, never reading
 *           past x[n-1]/y[n-1].
 * Fallback: plain SSE2 path (2-wide + scalar tail) for CPUs/OSes without
 *           usable 256-bit state.  Nothing outside this file is called.
 */
        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        /* cached capability: 0 = unknown, 1 = AVX+FMA, 2 = SSE2 only */
        movzbl  dot_cap(%rip), %eax
        testb   %al, %al
        jnz     .Ldispatch

        pushq   %rbx                    /* %cpuid clobbers %rbx            */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid
        testl   $(1 << 28), %ecx        /* AVX                             */
        jz      .Lcap_sse
        testl   $(1 << 12), %ecx        /* FMA3                            */
        jz      .Lcap_sse
        testl   $(1 << 27), %ecx        /* OSXSAVE                         */
        jz      .Lcap_sse
        xorl    %ecx, %ecx
        xgetbv
        andl    $6, %eax                /* XMM (bit 1) and YMM (bit 2)     */
        cmpl    $6, %eax
        jne     .Lcap_sse
        movb    $1, dot_cap(%rip)
        popq    %rbx
        movl    $1, %eax
        jmp     .Ldispatch

.Lcap_sse:
        movb    $2, dot_cap(%rip)
        popq    %rbx
        movl    $2, %eax

.Ldispatch:
        cmpl    $1, %eax
        je      .Lavx
        /* fall through to the SSE2 implementation                      */

/* ======================= SSE2 implementation ======================= */
.Lsse2:
        pxorpd  %xmm1, %xmm1            /* acc0: 2 packed doubles          */
        pxorpd  %xmm2, %xmm2            /* acc1: 2 packed doubles          */
        pxorpd  %xmm3, %xmm3            /* scalar leftover accumulator     */

        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n / 4                     */
        andq    $3, %rdi                /* rdi = n % 4                     */
        testq   %rcx, %rcx
        jz      .Lsse2_rest

        .align  16
.Lsse2_loop:
        movupd  (%rsi), %xmm4
        movupd  (%rdx), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm1
        movupd  16(%rsi), %xmm4
        movupd  16(%rdx), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm2
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lsse2_loop

.Lsse2_rest:
        cmpq    $2, %rdi
        jb      .Lsse2_odd
.Lsse2_pair:
        movupd  (%rsi), %xmm4
        movupd  (%rdx), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm1
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi
        cmpq    $2, %rdi
        jae     .Lsse2_pair

.Lsse2_odd:
        testq   %rdi, %rdi
        jz      .Lsse2_done
.Lsse2_last:
        movsd   (%rsi), %xmm4
        mulsd   (%rdx), %xmm4
        addsd   %xmm4, %xmm3
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsse2_last

.Lsse2_done:
        addpd   %xmm2, %xmm1            /* 4 partials                      */
        movapd  %xmm1, %xmm4
        unpckhpd %xmm4, %xmm4
        addsd   %xmm4, %xmm1
        addsd   %xmm3, %xmm1
        movapd  %xmm1, %xmm0
        ret

/* ==================== AVX + FMA implementation ==================== */
        .align  16
.Lavx:
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc0                            */
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc1                            */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc2                            */
        vxorpd  %ymm4, %ymm4, %ymm4     /* acc3                            */
        vxorpd  %ymm5, %ymm5, %ymm5     /* scalar leftover accumulator     */

        movq    %rdi, %rcx
        shrq    $4, %rcx                /* rcx = n / 16                    */
        andq    $15, %rdi               /* rdi = n % 16                    */
        testq   %rcx, %rcx
        jz      .Lavx_rest

        .align  16
.Lavx_loop:
        vmovupd (%rsi), %ymm6
        vmovupd 32(%rsi), %ymm7
        vmovupd 64(%rsi), %ymm8
        vmovupd 96(%rsi), %ymm9
        vfmadd231pd (%rdx), %ymm6, %ymm1
        vfmadd231pd 32(%rdx), %ymm7, %ymm2
        vfmadd231pd 64(%rdx), %ymm8, %ymm3
        vfmadd231pd 96(%rdx), %ymm9, %ymm4
        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jnz     .Lavx_loop

.Lavx_rest:
        cmpq    $4, %rdi
        jb      .Lavx_scalar
.Lavx_quad:
        vmovupd (%rsi), %ymm6
        vfmadd231pd (%rdx), %ymm6, %ymm1
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lavx_quad

.Lavx_scalar:
        testq   %rdi, %rdi
        jz      .Lavx_reduce
.Lavx_tail:
        vmovsd  (%rsi), %xmm6
        vfmadd231sd (%rdx), %xmm6, %xmm5
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lavx_tail

.Lavx_reduce:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1     /* 8 packed partials               */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1     /* 4 packed partials               */
        vhaddpd %xmm1, %xmm1, %xmm1     /* 2 partials in lane 0            */
        vaddsd  %xmm5, %xmm1, %xmm0     /* + scalar leftovers              */
        vzeroupper
        ret

        .size   dot, .-dot

        .data
        .align  1
dot_cap:
        .byte   0

        .section .note.GNU-stack,"",@progbits
