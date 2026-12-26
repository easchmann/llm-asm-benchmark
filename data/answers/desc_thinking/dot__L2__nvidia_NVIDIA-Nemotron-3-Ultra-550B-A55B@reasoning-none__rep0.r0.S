.section .text
.align 16
.globl dot
.type dot, @function

dot:
    /* System V AMD64 ABI:
     *   n   -> %rdi (long)
     *   x   -> %rsi (const double *)
     *   y   -> %rdx (const double *)
     *   return -> %xmm0 (double)
     */

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Check AVX2 support via CPUID leaf 7, subleaf 0, EBX bit 5 */
    pushq   %rbx
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $32, %ebx         /* AVX2 bit */
    popq    %rbx
    jnz     .Lavx2_path

    /* ---------- SSE2 fallback (2 doubles per iteration) ---------- */
    xorpd   %xmm0, %xmm0      /* accumulator = 0 */
    movq    %rdi, %rcx        /* copy n */
    shrq    $1, %rcx          /* rcx = n / 2 */
    jz      .Lsse_tail

.Lsse_loop:
    movupd  (%rsi), %xmm1     /* load 2 x */
    movupd  (%rdx), %xmm2     /* load 2 y */
    addq    $16, %rsi
    addq    $16, %rdx
    mulpd   %xmm2, %xmm1      /* x * y */
    addpd   %xmm1, %xmm0      /* accumulate */
    decq    %rcx
    jnz     .Lsse_loop

.Lsse_tail:
    testb   $1, %dil          /* odd element? */
    jz      .Lhorizontal_add_sse
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0

.Lhorizontal_add_sse:
    /* xmm0 = [sum1 | sum0] -> sum0 + sum1 */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1     /* xmm1 = [sum1 | sum1] */
    addsd   %xmm1, %xmm0      /* xmm0[0] = sum0 + sum1 */
    ret

/* ---------- AVX2 path (4 doubles per iteration) ---------- */
.Lavx2_path:
    vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator = 0 */
    movq    %rdi, %rcx
    shrq    $2, %rcx                  /* rcx = n / 4 */
    jz      .Lavx_tail

.Lavx_loop:
    vmovupd (%rsi), %ymm1             /* load 4 x */
    vmovupd (%rdx), %ymm2             /* load 4 y */
    addq    $32, %rsi
    addq    $32, %rdx
    vmulpd  %ymm2, %ymm1, %ymm1       /* x * y */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */
    decq    %rcx
    jnz     .Lavx_loop

.Lavx_tail:
    /* Handle remaining 0-3 elements with SSE2 */
    movq    %rdi, %rcx
    andq    $3, %rcx                  /* rcx = n % 4 */
    jz      .Lhorizontal_add_avx

    vzeroupper                        /* transition to SSE */

.Lavx_scalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0              /* xmm0 holds low 64 bits of sum */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lavx_scalar_loop

.Lhorizontal_add_avx:
    /* Reduce ymm0 (4 doubles) -> xmm0 (1 double) */
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add within 128-bit */
    ret

.Lreturn_zero:
    xorpd   %xmm0, %xmm0
    ret

.size dot, .-dot
