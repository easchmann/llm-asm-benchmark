/* nrm2 — Euclidean (L2) norm of a double vector.
 *
 *   double nrm2(long n, const double *x);
 *
 * System V AMD64 ABI:  n = %rdi,  x = %rsi,  return value = %xmm0
 *
 * Strategy (AT&T syntax, GNU assembler, x86-64 Linux):
 *   - wide body:  16 elements per iteration, 4 x 256-bit accumulators,
 *   - block tail:  4 elements per iteration (1 x 256-bit accumulator),
 *   - scalar tail: n & 3 elements processed one at a time,
 *   - horizontal reduction + vsqrtsd.
 * AVX (VEX-encoded) instructions only; no FMA, no AVX-512, no calls.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* ---------- derive the three trip counts from n ---------- */
    movq    %rdi, %rax
    shrq    $2, %rax            /* %rax = nb = n >> 2   (# of 4-element blocks) */
    movq    %rax, %rcx
    shrq    $2, %rcx            /* %rcx = nw = n >> 4   (# of 16-element groups) */
    movq    %rax, %r8
    andq    $3, %r8             /* %r8  = nb & 3        (# of leftover blocks)   */
    movq    %rdi, %rdx
    andq    $3, %rdx            /* %rdx = n & 3         (# of scalar leftovers)  */

    /* n  == 16*nw + 4*(nb&3) + (n&3)   ⇒ the three parts cover x exactly */

    /* ---------- zero the accumulators ---------- */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %xmm8, %xmm8, %xmm8    /* scalar tail accumulator */

    /* ---------- Loop A: wide body, 16 elements (128 bytes) ---------- */
    testq   %rcx, %rcx
    je      .Lblock_loop
.Lwide_loop:
    vmovupd 0(%rsi),   %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    vmovupd 32(%rsi),  %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5

    vmovupd 64(%rsi),  %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6

    vmovupd 96(%rsi),  %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $128, %rsi
    decq    %rcx
    jne     .Lwide_loop

    /* ---------- Loop B: leftover 4-element blocks ---------- */
.Lblock_loop:
    testq   %r8, %r8
    je      .Lscalar_loop
.Lblock_body:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $32, %rsi
    decq    %r8
    jne     .Lblock_body

    /* ---------- Loop C: scalar tail, n & 3 elements ---------- */
.Lscalar_loop:
    testq   %rdx, %rdx
    je      .Lreduce
.Lscalar_body:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

    addq    $8, %rsi
    decq    %rdx
    jne     .Lscalar_body

    /* ---------- horizontal reduction + sqrt ---------- */
.Lreduce:
    vaddpd  %ymm7, %ymm4, %ymm4     /* ymm4 = a0+a3 | a1+a4 | a2+a5 | a3+a6, per lane */
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4     /* ymm4: 4 lane partial sums */

    vextractf128 $1, %ymm4, %xmm1   /* fold high 128 bits into low 128 bits */
    vaddpd  %xmm4, %xmm1, %xmm1     /* xmm1 = [ s0+s2 , s1+s3 ] */

    vpermilpd $1, %xmm1, %xmm2      /* swap the two lanes */
    vaddsd  %xmm1, %xmm2, %xmm0     /* xmm0 = full sum of squares */

    vaddsd  %xmm8, %xmm0, %xmm0     /* add the scalar-tail contribution */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
