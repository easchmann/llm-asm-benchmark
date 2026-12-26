.code64
.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    /* %rdi = n (long), %rsi = x (const double *) */
    /* Return value in %xmm0 */

    mov     %rdi, %rax            /* %rax = n */
    and     $-4, %rax             /* %rax = n & -4 (largest multiple of 4 <= n) */

    vxorpd  %ymm0, %ymm0, %ymm0   /* Clear vector accumulator (sum of squares) */
    xor     %rcx, %rcx            /* %rcx = element index i = 0 */

    test    %rax, %rax
    jz      .Lscalar              /* Skip vector loop if n < 4 */

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1  /* Load 4 doubles (unaligned) */
    vmulpd  %ymm1, %ymm1, %ymm1   /* Square each element */
    vaddpd  %ymm1, %ymm0, %ymm0   /* Accumulate */
    add     $4, %rcx              /* i += 4 */
    cmp     %rax, %rcx
    jl      .Lvector

.Lscalar:
    /* Reduce %ymm0 (4 lanes) to %xmm0 (low lane) */
    vextractf128 $1, %ymm0, %xmm1  /* High 128 bits -> %xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0    /* Add high to low (2 lanes in %xmm0) */
    vhaddpd %xmm0, %xmm0, %xmm0    /* Horizontal add -> sum in low 64 bits of %xmm0 */

    /* Scalar tail loop for remaining elements (n % 4) */
    cmp     %rdi, %rcx
    jge     .Lsqrt                 /* No tail elements */

.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1   /* Load double */
    vmulsd  %xmm1, %xmm1, %xmm1    /* Square */
    vaddsd  %xmm1, %xmm0, %xmm0    /* Accumulate into low lane */
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0    /* Square root of the sum */
    vzeroupper                     /* Clean upper YMM state for ABI */
    ret

.size nrm2, .-nrm2
