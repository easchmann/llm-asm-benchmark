/*
 * nrm2 - Euclidean norm of a double precision vector
 * double nrm2(long n, const double *x)
 *
 * Calling convention (System V AMD64 ABI):
 *   n  in %rdi
 *   x  in %rsi
 *   return in %xmm0
 *
 * Implementation:
 *   Vectorized inner product with four independent accumulators using
 *   AVX2 (YMM) registers, fallback to SSE2 for the tail, and a fast
 *   AVX2 horizontal reduction.  If AVX2 is not available at runtime,
 *   the code falls back to a pure SSE2 loop.
 */

.section .rodata
.align 32
/* Mask for partial-vector loads (1..3 elements) - one per element count */
partial_mask:
    .quad 0x0000000000000000, 0x0000000000000000  /* 0 elements (unused) */
    .quad 0xFFFFFFFFFFFFFFFF, 0x0000000000000000  /* 1 element  */
    .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF  /* 2 elements */
    .quad 0xFFFFFFFFFFFFFFFF, 0xFFFFFFFFFFFFFFFF  /* 3 elements (2nd reg all ones) */

.section .text
.align 16
.globl nrm2
.type nrm2, @function
nrm2:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers we will clobber
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12            /* n  */
    movq    %rsi, %r13            /* x  */

    testq   %r12, %r12
    jle     .Lreturn_zero         /* n <= 0 (should not happen per spec) */

    /* ------------------------------------------------------------
     * CPUID feature detection for AVX2 (once per process)
     * ------------------------------------------------------------ */
    movl    $1, %eax
    cpuid
    /* AVX2 bit is EBX bit 5 (0x20) */
    testl   $0x20, %ebx
    jz      .Lsse2_path           /* No AVX2 -> use SSE2 */

    /* OS support for XSAVE / YMM state (ECX bit 27) */
    movl    $1, %eax
    cpuid
    testl   $0x08000000, %ecx
    jz      .Lsse2_path           /* No OS support -> SSE2 */

    /* ------------------------------------------------------------
     * AVX2 vectorized loop (4 YMM accumulators = 32 doubles/iter)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0   /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* acc3 */

    movq    %r12, %rax
    shrq    $5, %rax              /* n / 32 */
    testq   %rax, %rax
    jz      .Lavx2_tail_loop_entry

    leaq    (%r13), %r14          /* pointer */
    leaq    (%r13,%r12,8), %r15   /* end pointer */

.Lavx2_loop:
    vmovupd (%r14), %ymm4
    vmovupd 32(%r14), %ymm5
    vmovupd 64(%r14), %ymm6
    vmovupd 96(%r14), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $32, %r14
    decq    %rax
    jnz     .Lavx2_loop

    /* Horizontal reduction of the four YMM accumulators -> %ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* YMM horizontal sum -> low 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Remaining elements (n % 32) */
    movq    %r12, %rax
    andq    $31, %rax
    testq   %rax, %rax
    jz      .Lsqrt_done

    movq    %rax, %rcx
    vxorpd  %xmm1, %xmm1, %xmm1   /* scalar/tail accumulator */

.Lavx2_tail_loop_entry:
.Lavx2_tail_loop:
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r14
    decq    %rcx
    jnz     .Lavx2_tail_loop

    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lsqrt_done

/* ------------------------------------------------------------
 * SSE2 fallback path (2 accumulators, 2 doubles/iter)
 * ------------------------------------------------------------ */
.Lsse2_path:
    xorpd   %xmm0, %xmm0          /* acc0 */
    xorpd   %xmm1, %xmm1          /* acc1 */

    movq    %r12, %rax
    shrq    $2, %rax              /* n / 4 (2 per iter, 2 acc) */
    testq   %rax, %rax
    jz      .Lsse2_tail

    leaq    (%r13), %r14

.Lsse2_loop:
    movupd  (%r14), %xmm2
    movupd  16(%r14), %xmm3

    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3

    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1

    addq    $32, %r14
    decq    %rax
    jnz     .Lsse2_loop

    addpd   %xmm1, %xmm0
    haddpd  %xmm0, %xmm0          /* horizontal sum */

.Lsse2_tail:
    movq    %r12, %rax
    andq    $3, %rax              /* n % 4 */
    testq   %rax, %rax
    jz      .Lsqrt_done

    movq    %rax, %rcx
    xorpd   %xmm1, %xmm1

.Lsse2_tail_loop:
    movsd   (%r14), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %r14
    decq    %rcx
    jnz     .Lsse2_tail_loop

    addsd   %xmm1, %xmm0

/* ------------------------------------------------------------
 * Final square root and return
 * ------------------------------------------------------------ */
.Lsqrt_done:
    vsqrtsd %xmm0, %xmm0, %xmm0
    jmp     .Lreturn

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0

.Lreturn:
    /* --------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size nrm2, .-nrm2
