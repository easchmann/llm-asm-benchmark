/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0.
 *
 * AVX-vectorized (4 doubles per iteration) plus a scalar epilogue.
 * No AVX-512, no external calls.
 *
 * Key AVX correctness detail: any VEX.128 instruction whose destination
 * register is written as an XMM register (e.g. "vaddsd %xmm0, %xmm1, %xmm1")
 * also ZEROES bits 255:128 of the corresponding YMM register.  Adding the
 * tail products directly into lane 0 of the vector accumulator %ymm1 would
 * therefore destroy the partial sums living in lanes 2 and 3.  Hence the
 * tail products are accumulated in a separate XMM accumulator (%xmm3),
 * which is folded into the horizontal reduction afterwards.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* %rdi = n, %rsi = x, %rdx = y */

        /* %ymm1: four running sums a0..a3 for the vector loop */
        vxorpd  %ymm1, %ymm1, %ymm1
        /* %xmm3: scalar accumulator for the tail elements */
        vxorpd  %xmm3, %xmm3, %xmm3

        /* Number of elements handled by the vector loop:
           %rcx = n - (n mod 4)  (floor down to a multiple of 4) */
        movq    %rdi, %rcx
        andq    $-4, %rcx
        xorl    %eax, %eax              /* i = 0 */
        testq   %rcx, %rcx
        je      .Ltail

.Lvec_loop:
        vmovupd (%rsi,%rax,8), %ymm0          /* ymm0 = x[i..i+3]         */
        vmulpd  (%rdx,%rax,8), %ymm0, %ymm0   /* ymm0 = x[i..i+3]*y[i..]  */
        vaddpd  %ymm0, %ymm1, %ymm1           /* accumulate               */
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lvec_loop

.Ltail:
        cmpq    %rdi, %rax
        jae     .Lreduce
.Ltail_loop:
        vmovsd  (%rsi,%rax,8), %xmm0          /* xmm0 = x[i]              */
        vmulsd  (%rdx,%rax,8), %xmm0, %xmm0   /* xmm0 = x[i] * y[i]       */
        vaddsd  %xmm0, %xmm3, %xmm3           /* separate tail accumulator */
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail_loop

.Lreduce:
        /* Extract (a2, a3) BEFORE any 128-bit-destination instruction
           zeroes the upper half of %ymm1. */
        vextractf128 $1, %ymm1, %xmm2         /* xmm2 = (a2, a3)          */
        /* Fold the tail sum into lane 0.  This vaddsd zeroes ymm1's upper
           half, but it has already been extracted and is no longer needed.
           Lanes 0/1 of %xmm1 keep (a0 + tail, a1). */
        vaddsd  %xmm3, %xmm1, %xmm1
        /* (a0+tail+a2, a1+a3) */
        vaddpd  %xmm2, %xmm1, %xmm1
        /* Horizontal sum: both lanes become the grand total. */
        vhaddpd %xmm1, %xmm1, %xmm0           /* xmm0 low 64 bits = sum   */
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
