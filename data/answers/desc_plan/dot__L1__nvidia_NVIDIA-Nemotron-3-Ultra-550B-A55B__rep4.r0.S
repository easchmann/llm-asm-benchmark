/* double dot(long n, const double *x, const double *y) */
/* System V AMD64 calling convention: */
/*   n  -> RDI */
/*   x  -> RSI */
/*   y  -> RDX */
/*   returns double in XMM0 */

.section .text
.global dot
.type dot, @function

dot:
    /* Copy n to RCX for loop counter */
    movq    %rdi, %rcx

    /* Zero vector accumulator (YMM0) */
    vxorpd  %ymm0, %ymm0, %ymm0

.Lvec:
    /* Process 4 doubles per iteration while RCX >= 4 */
    cmpq    $4, %rcx
    jl      .Lscalar

    /* Load 4 doubles from x and y (unaligned) */
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    /* Element-wise multiply: ymm1 = ymm1 * ymm2 */
    vmulpd  %ymm2, %ymm1, %ymm1

    /* Accumulate into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Advance pointers by 32 bytes (4 * 8) */
    addq    $32, %rsi
    addq    $32, %rdx

    /* Decrement counter by 4 */
    subq    $4, %rcx
    jmp     .Lvec

.Lscalar:
    /* Horizontal reduction of YMM0 to scalar in XMM0 */
    vextractf128 $1, %ymm0, %xmm1   /* Extract high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0     /* Add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0     /* Horizontal add -> sum in low 64 bits */

    /* Handle remaining 0-3 elements */
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1           /* Load x[i] */
    mulsd   (%rdx), %xmm1           /* Multiply by y[i] */
    addsd   %xmm1, %xmm0            /* Add to scalar accumulator */

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    /* Clear upper YMM state for SSE compatibility */
    vzeroupper
    ret

.size dot, .-dot
