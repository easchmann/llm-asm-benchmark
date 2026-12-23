/*
 * double nrm2(long n, const double *x)
 *
 * Returns  ||x||_2 = sqrt( sum_i x[i]^2 )   (System V AMD64, no external calls)
 *
 * Algorithm (two passes over the data):
 *
 *   pass 1 :  M = max_i |x[i]|
 *   pass 2 :  S = sum_i ( x[i] * f )^2 ,  f = 2^(1-e),
 *             where e is the binary exponent of M.
 *             With this exact power-of-two scaling  M*f  lies in [2,4),
 *             so no square can overflow and tiny values underflow only
 *             when their contribution is utterly negligible.
 *
 *   result = sqrt(S) / f        (two exact divisions by powers of two)
 *
 * f is kept as a product of two exactly representable powers of two (sA, sB)
 * so that even a subnormal maximum M is handled without ever constructing an
 * out-of-range scale constant.  For the (E = 2047) inf/NaN case the scale is
 * simply 1.0, which makes the sum inf or NaN, i.e. the correct answer.
 *
 * Bounds: n & 3 elements are handled first in a scalar loop, then n >> 2
 * groups of 4 doubles with 256-bit vectors; the array is never read out of
 * bounds.
 */

        .text

        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        testq   %rdi, %rdi
        jle     .Lzero

        movq    %rdi, %r11              /* r11 = n                */
        movq    %rsi, %r10              /* r10 = base pointer x   */

        /* ---------------- pass 1 : M = max |x[i]| ---------------- */
        vbroadcastsd .Lsignmask(%rip), %ymm15   /* |x| mask         */
        vxorpd  %ymm14, %ymm14, %ymm14         /* vector maxima     */
        vxorpd  %xmm13, %xmm13, %xmm13         /* scalar maxima     */

        movq    %r11, %rcx
        andq    $3, %rcx                        /* n & 3             */
        jz      .Lp1_vec
.Lp1_head:
        vmovsd  (%rsi), %xmm0
        vandpd  %xmm15, %xmm0, %xmm0
        vmaxsd  %xmm0, %xmm13, %xmm13
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lp1_head
.Lp1_vec:
        movq    %r11, %r8
        shrq    $2, %r8                         /* n >> 2            */
        jz      .Lp1_red
        .p2align 4
.Lp1_loop:
        vmovupd (%rsi), %ymm0
        vandpd  %ymm15, %ymm0, %ymm0
        vmaxpd  %ymm0, %ymm14, %ymm14
        addq    $32, %rsi
        decq    %r8
        jnz     .Lp1_loop
.Lp1_red:
        vextractf128 $1, %ymm14, %xmm0
        vmaxpd  %xmm14, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmaxsd  %xmm13, %xmm0, %xmm10          /* xmm10 = M >= 0    */

        /* ------------- choose exact scale sA * sB ----------------- */
        /* Default (used for 0 handled below and for inf/NaN): 1.0   */
        vmovsd  .Lone(%rip), %xmm12             /* sA = 1.0          */
        vmovsd  .Lone(%rip), %xmm11             /* sB = 1.0          */

        vmovq   %xmm10, %rax
        testq   %rax, %rax
        je      .Lzero                          /* M == 0            */
        movq    %rax, %rdx
        shrq    $52, %rdx
        andl    $0x7ff, %edx                    /* E = biased exponent */
        cmpl    $0x7ff, %edx
        je      .Lbroadcast                     /* inf / NaN : scale 1 */
        testl   %edx, %edx
        jz      .Lsubnorm                       /* subnormal M        */

        /* normal M: sA = 2^(1024-E) = bits ((2047-E) << 52) */
        movl    $2047, %ecx
        subl    %edx, %ecx
        movq    %rcx, %rax
        shlq    $52, %rax
        vmovq   %rax, %xmm12
        jmp     .Lbroadcast

.Lsubnorm:
        /* M subnormal: normalise with 2^1023, then use the normal rule */
        vmovsd  .L2p1023(%rip), %xmm12          /* sA = 2^1023       */
        vmulsd  %xmm12, %xmm10, %xmm10          /* M*2^1023, exact   */
        vmovq   %xmm10, %rax
        shrq    $52, %rax
        andl    $0x7ff, %eax                    /* E1                */
        movl    $2047, %ecx
        subl    %eax, %ecx
        movq    %rcx, %rax
        shlq    $52, %rax
        vmovq   %rax, %xmm11                    /* sB = 2^(1024-E1)  */

.Lbroadcast:
        vbroadcastsd %xmm12, %ymm8
        vbroadcastsd %xmm11, %ymm9

        /* ----------- pass 2 : S = sum (x[i]*sA*sB)^2 -------------- */
        movq    %r10, %rsi
        vxorpd  %ymm14, %ymm14, %ymm14         /* vector accumulator */
        vxorpd  %xmm13, %xmm13, %xmm13         /* scalar head acc.   */

        movq    %r11, %rcx
        andq    $3, %rcx
        jz      .Lp2_vec
.Lp2_head:
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm13, %xmm13
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lp2_head
.Lp2_vec:
        movq    %r11, %r8
        shrq    $2, %r8
        jz      .Lp2_red
        .p2align 4
.Lp2_loop:
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm8, %ymm0, %ymm0
        vmulpd  %ymm9, %ymm0, %ymm0
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm14, %ymm14
        addq    $32, %rsi
        decq    %r8
        jnz     .Lp2_loop

.Lp2_red:
        vextractf128 $1, %ymm14, %xmm0
        vaddpd  %xmm14, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm13, %xmm0, %xmm0           /* S                  */
        vsqrtsd %xmm0, %xmm0, %xmm0            /* sqrt(S)            */
        vdivsd  %xmm12, %xmm0, %xmm0           /* / sA               */
        vdivsd  %xmm11, %xmm0, %xmm0           /* / sB               */
        vzeroupper
        ret

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0            /* +0.0               */
        vzeroupper
        ret
        .size   nrm2, .-nrm2

        .section .rodata
        .align 8
.Lsignmask:
        .quad   0x7fffffffffffffff              /* sign bit mask      */
.Lone:
        .quad   0x3ff0000000000000              /* 1.0                */
.L2p1023:
        .quad   0x7fe0000000000000              /* 2^1023             */

        .section .note.GNU-stack,"",@progbits
