/*
 * double nrm2(long n, const double *x)
 *
 * System V AMD64 ABI: n -> %rdi, x -> %rsi, result -> %xmm0.
 *
 * The computation is done as
 *
 *     s      = max_i |x_i|
 *     result = s * sqrt( sum_i (x_i / s)^2 )
 *
 * so that no intermediate quantity can overflow or underflow (all ratios
 * lie in [0,1]).  Two passes over the data are used:
 *   pass 1 : detect any NaN / ±inf and compute s = max |x|
 *   pass 2 : accumulate ssq = sum (x_i / s)^2
 * Special values are reported directly: a NaN in x gives NaN, an infinity
 * in x (and no NaN) gives +inf, an all-zero x gives +0.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        testq   %rdi, %rdi
        jle     .Lzero                      /* n <= 0 (defensive) */
        movq    %rsi, %r8                   /* cursor   */
        movq    %rdi, %rcx                  /* remaining */

        vbroadcastsd .LCabs(%rip), %ymm7    /* mask that clears the sign bit */
        vpxor   %ymm4, %ymm4, %ymm4         /* running max of |x_i| */
        vpxor   %ymm5, %ymm5, %ymm5         /* NaN flags */

        /* ---- pass 1 : NaN detection + max |x_i| (8 doubles per trip) ---- */
        .p2align 4
.Lpass1:
        cmpq    $8, %rcx
        jb      .Lpass1_tail
        vmovupd (%r8), %ymm0
        vmovupd 32(%r8), %ymm1
        addq    $64, %r8
        subq    $8, %rcx
        vcmppd  $3, %ymm0, %ymm0, %ymm2     /* unordered => NaN */
        vcmppd  $3, %ymm1, %ymm1, %ymm3
        vpor    %ymm2, %ymm5, %ymm5
        vpor    %ymm3, %ymm5, %ymm5
        vandpd  %ymm7, %ymm0, %ymm0         /* |x| */
        vandpd  %ymm7, %ymm1, %ymm1
        vmaxpd  %ymm0, %ymm4, %ymm4
        vmaxpd  %ymm1, %ymm4, %ymm4
        jmp     .Lpass1

.Lpass1_tail:
        vpmovmskb %ymm5, %eax
        testl   %eax, %eax
        jnz     .Lnan                       /* a NaN was seen */

        /* horizontal max of %ymm4 -> %xmm0 */
        vextractf128 $1, %ymm4, %xmm1
        vmaxpd  %xmm1, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm1
        vmaxsd  %xmm1, %xmm4, %xmm0

        /* scalar leftovers (< 8 elements) */
        testq   %rcx, %rcx
        jz      .Lpass1_done
.Lpass1_sloop:
        vmovsd  (%r8), %xmm1
        addq    $8, %r8
        subq    $1, %rcx
        vucomisd %xmm1, %xmm1
        jp      .Lnan
        vandpd  %xmm7, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        testq   %rcx, %rcx
        jnz     .Lpass1_sloop

.Lpass1_done:
        vpxor   %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        je      .Lzero                      /* every |x_i| == 0 */
        vcomisd .LCinf(%rip), %xmm0
        je      .Linf                       /* some |x_i| == +inf */

        /* ---- pass 2 : ssq = sum (x_i / s)^2 ---------------------------- */
        vbroadcastsd %xmm0, %ymm8           /* s in every lane */
        vpxor   %ymm12, %ymm12, %ymm12
        vpxor   %ymm13, %ymm13, %ymm13
        vpxor   %ymm14, %ymm14, %ymm14
        vpxor   %ymm15, %ymm15, %ymm15

        movq    %rsi, %r8
        movq    %rdi, %rcx
        .p2align 4
.Lpass2:
        cmpq    $16, %rcx
        jb      .Lpass2_tail4
        vmovupd (%r8), %ymm0
        vmovupd 32(%r8), %ymm1
        vmovupd 64(%r8), %ymm2
        vmovupd 96(%r8), %ymm3
        addq    $128, %r8
        subq    $16, %rcx
        vdivpd  %ymm8, %ymm0, %ymm0         /* x / s */
        vdivpd  %ymm8, %ymm1, %ymm1
        vdivpd  %ymm8, %ymm2, %ymm2
        vdivpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm0, %ymm0, %ymm0         /* (x/s)^2 */
        vmulpd  %ymm1, %ymm1, %ymm1
        vmulpd  %ymm2, %ymm2, %ymm2
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm12, %ymm12       /* four independent accumulators */
        vaddpd  %ymm1, %ymm13, %ymm13
        vaddpd  %ymm2, %ymm14, %ymm14
        vaddpd  %ymm3, %ymm15, %ymm15
        jmp     .Lpass2

.Lpass2_tail4:
        cmpq    $4, %rcx
        jb      .Lpass2_tail1
        vmovupd (%r8), %ymm0
        addq    $32, %r8
        subq    $4, %rcx
        vdivpd  %ymm8, %ymm0, %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm12, %ymm12
        jmp     .Lpass2_tail4

.Lpass2_tail1:
        vpxor   %xmm11, %xmm11, %xmm11      /* scalar accumulator */
        testq   %rcx, %rcx
        jz      .Lpass2_done
.Lpass2_sloop:
        vmovsd  (%r8), %xmm0
        addq    $8, %r8
        subq    $1, %rcx
        vdivsd  %xmm8, %xmm0, %xmm0         /* x / s */
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm11, %xmm11
        testq   %rcx, %rcx
        jnz     .Lpass2_sloop

        /* ---- horizontal sum, then s * sqrt(ssq) ------------------------ */
.Lpass2_done:
        vaddpd  %ymm13, %ymm12, %ymm12
        vaddpd  %ymm15, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm12, %ymm12
        vextractf128 $1, %ymm12, %xmm13
        vaddpd  %xmm13, %xmm12, %xmm12
        vpermilpd $1, %xmm12, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12      /* also the scalar leftovers */
        vsqrtsd %xmm12, %xmm12, %xmm12
        vmulsd  %xmm8, %xmm12, %xmm0        /* result = s * sqrt(ssq) */
        ret

        /* ---- special cases ------------------------------------------------ */
.Lnan:
        vmovsd  .LCnan(%rip), %xmm0
        ret
.Linf:
        vmovsd  .LCinf(%rip), %xmm0
        ret
.Lzero:
        vpxor   %xmm0, %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2

        .section .rodata,"a",@progbits
        .align 8
.LCabs:
        .quad   0x7fffffffffffffff          /* 0x7ff... clear sign */
.LCinf:
        .quad   0x7ff0000000000000          /* +infinity */
.LCnan:
        .quad   0x7ff8000000000000          /* quiet NaN */
