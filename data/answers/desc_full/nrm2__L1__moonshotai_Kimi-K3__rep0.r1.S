/* ------------------------------------------------------------------ */
/* double nrm2(long n, const double *x)                                */
/*                                                                     */
/*   rdi = n   (n >= 1)                                                */
/*   rsi = x   (array of n doubles)                                    */
/*                                                                     */
/* Computes sqrt( sum_{i=0}^{n-1} x[i]*x[i] ) and returns it in xmm0. */
/*                                                                     */
/* The CPU is probed at run time (CPUID + XGETBV).  When 256-bit AVX  */
/* state is enabled by both the CPU and the OS, an AVX kernel using   */
/* four YMM accumulators (16 doubles per iteration) is used;          */
/* otherwise a baseline x86-64 SSE2 kernel is used.  No functions are */
/* called.                                                             */
/* ------------------------------------------------------------------ */

        .text
        .globl  nrm2
        .type   nrm2, @function

nrm2:
        /* ---- runtime dispatch: is AVX usable? ---- */
        pushq   %rbx                    /* cpuid clobbers rbx */
        movl    $1, %eax
        cpuid                           /* leaf 1: ecx = feature bits */
        popq    %rbx
        movl    %ecx, %eax
        andl    $0x18000000, %eax       /* bit 27 = OSXSAVE, bit 28 = AVX */
        cmpl    $0x18000000, %eax
        jne     .Lsse2_entry
        xorl    %ecx, %ecx
        xgetbv                          /* edx:eax = XCR0 */
        andl    $0x6, %eax              /* XMM (bit 1) + YMM (bit 2) state */
        cmpl    $0x6, %eax
        jne     .Lsse2_entry

        /* ================= AVX path ================= */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator 2 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* accumulator 3 */

        movq    %rdi, %rax
        shrq    $4, %rax                /* number of full 16-double blocks */
        jz      .Lavx_blocks4
        .p2align 4
.Lavx_loop16:
        vmovupd   (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7
        vmulpd  %ymm4, %ymm4, %ymm4     /* x[i]^2 */
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        decq    %rax
        jnz     .Lavx_loop16

.Lavx_blocks4:                          /* handle (n % 16) / 4 vectors */
        movq    %rdi, %rax
        andl    $15, %eax
        shrl    $2, %eax                /* 0..3 remaining 4-double blocks */
        jz      .Lavx_reduce
        .p2align 4
.Lavx_loop4:
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        decl    %eax
        jnz     .Lavx_loop4

        /* Reduce the four YMM accumulators to a scalar in xmm0 BEFORE
           processing the scalar tail.  This ordering matters: a
           VEX-encoded scalar add (vaddsd writing %xmm0) zeroes bits
           255:128 of %ymm0, which would otherwise destroy the partial
           sums living in the upper lanes of the accumulator. */
.Lavx_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1   /* high 128 bits */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [lo0+hi0, lo1+hi1] */
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* vector total in lane 0 */

        /* ---- scalar tail: n % 4 elements ----
           Only lane 0 of xmm0 is live from here on, so the lane
           zeroing performed by these scalar ops is harmless. */
        andl    $3, %edi
        jz      .Lavx_sqrt
.Lavx_tail_loop:
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rsi
        decl    %edi
        jnz     .Lavx_tail_loop

.Lavx_sqrt:
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper                      /* avoid AVX/SSE transition penalty */
        ret

        /* ================= SSE2 path (always available) ================= */
.Lsse2_entry:
        xorpd   %xmm0, %xmm0            /* accumulator 0 */
        xorpd   %xmm1, %xmm1            /* accumulator 1 */

        movq    %rdi, %rax
        shrq    $2, %rax                /* number of full 4-double blocks */
        jz      .Lsse_tail
        .p2align 4
.Lsse_loop4:
        movupd  (%rsi), %xmm2
        movupd 16(%rsi), %xmm3
        mulpd   %xmm2, %xmm2            /* x[i]^2 */
        mulpd   %xmm3, %xmm3
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm1
        addq    $32, %rsi
        decq    %rax
        jnz     .Lsse_loop4

.Lsse_tail:                             /* handle n % 4 scalars */
        andl    $3, %edi
        jz      .Lsse_reduce
.Lsse_tail_loop:
        movsd   (%rsi), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm0
        addq    $8, %rsi
        decl    %edi
        jnz     .Lsse_tail_loop

.Lsse_reduce:                           /* horizontal sum */
        addpd   %xmm1, %xmm0
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           /* high lane into low */
        addsd   %xmm1, %xmm0            /* total sum in lane 0 */
        sqrtsd  %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2
        .section .note.GNU-stack,"",@progbits
