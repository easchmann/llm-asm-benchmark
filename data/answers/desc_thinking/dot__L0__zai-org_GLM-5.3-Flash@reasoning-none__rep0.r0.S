/*
 * dot.S — double dot(long n, const double *x, const double *y)
 *
 * System V x86-64 (Linux), GNU assembler, AT&T syntax.
 *   args: %rdi = n, %rsi = x, %rdx = y
 *   returns sum of x[i]*y[i] in %xmm0
 *
 * Structure:
 *   1) scalar prologue handles n % 4 elements,
 *   2) AVX main loop processes 8 doubles/iteration with two independent
 *      256-bit accumulators (%ymm0, %ymm3) to hide add latency,
 *   3) one extra 4-double block when bit 2 of n is set,
 *   4) horizontal reduction of the accumulators.
 *
 * All memory operands are used with unaligned-safe loads (vmovupd/vmovsd),
 * so any pointer alignment works for any runtime n. No AVX-512, no calls,
 * no stack usage, no callee-saved registers touched.
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4

dot:
    /* zero both 256-bit accumulators (VEX-128 vxorpd clears all of ymm) */
    vxorpd  %xmm0, %xmm0, %xmm0         /* accumulator A = 0 */
    vxorpd  %xmm3, %xmm3, %xmm3         /* accumulator B = 0 */

    /* ---------- scalar prologue: n % 4 elements ---------- */
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Lvector
.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar

    /* ---------- main AVX loop: 8 doubles per iteration ---------- */
.Lvector:
    movq    %rdi, %rax
    shrq    $3, %rax                    /* number of full 8-double blocks */
    testq   %rax, %rax
    jz      .Lmaybe4
.Lloop8:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd  (%rdx), %ymm1, %ymm1
    vmulpd  32(%rdx), %ymm2, %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0         /* acc A: doubles 0..3 of block */
    vaddpd  %ymm2, %ymm3, %ymm3         /* acc B: doubles 4..7 of block */
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rax
    jnz     .Lloop8

    /* ---------- one extra 4-double block? ---------- */
.Lmaybe4:
    movq    %rdi, %rax
    andq    $4, %rax
    jz      .Lreduce
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx

    /* ---------- horizontal reduction ---------- */
.Lreduce:
    vaddpd  %ymm3, %ymm0, %ymm0         /* ymm0 = [u0 u1 u2 u3] (A + B) */
    vextractf128 $0x1, %ymm0, %xmm1     /* xmm1 = [u2 u3] */
    vaddpd  %xmm1, %xmm0, %xmm0         /* xmm0 = [u0+u2, u1+u3] */
    vhaddpd %xmm0, %xmm0, %xmm0         /* lane 0 = (u0+u2) + (u1+u3) */
    vzeroupper
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
