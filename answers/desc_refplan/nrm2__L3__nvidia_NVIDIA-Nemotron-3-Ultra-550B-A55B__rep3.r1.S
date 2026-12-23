.code64
.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    /* rdi = n (long), rsi = x (const double *) */
    /* Return value in xmm0 */

    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n & -4 (largest multiple of 4 <= n) */

    vxorpd  ymm0, ymm0, ymm0    /* Clear vector accumulator (sum of squares) */
    xor     rcx, rcx            /* rcx = element index i = 0 */

    test    rax, rax
    jz      .Lscalar            /* Skip vector loop if n < 4 */

.Lvector:
    vmovupd ymm1, (%rsi,%rcx,8) /* Load 4 doubles (unaligned) */
    vmulpd  ymm1, ymm1, ymm1    /* Square each element */
    vaddpd  ymm0, ymm0, ymm1    /* Accumulate */
    add     rcx, 4              /* i += 4 */
    cmp     rcx, rax
    jl      .Lvector

.Lscalar:
    /* Reduce ymm0 (4 lanes) to xmm0 (low lane) */
    vextractf128 xmm1, ymm0, 1  /* High 128 bits -> xmm1 */
    vaddpd  xmm0, xmm0, xmm1    /* Add high to low (2 lanes in xmm0) */
    vhaddpd xmm0, xmm0, xmm0    /* Horizontal add -> sum in low 64 bits of xmm0 */

    /* Scalar tail loop for remaining elements (n % 4) */
    cmp     rcx, rdi
    jge     .Lsqrt              /* No tail elements */

.Lscalar_loop:
    movsd   xmm1, (%rsi,%rcx,8) /* Load double */
    mulsd   xmm1, xmm1          /* Square */
    addsd   xmm0, xmm1          /* Accumulate into low lane */
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_loop

.Lsqrt:
    vsqrtsd xmm0, xmm0, xmm0    /* Square root of the sum */
    vzeroupper                  /* Clean upper YMM state for ABI */
    ret

.size nrm2, .-nrm2
