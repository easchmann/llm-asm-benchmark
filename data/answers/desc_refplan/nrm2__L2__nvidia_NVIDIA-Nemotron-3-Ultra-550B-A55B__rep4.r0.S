/* double nrm2(long n, const double *x)
 * Euclidean norm ||x||_2 = sqrt(sum(x[i]^2)).
 * System V AMD64 ABI: n in rdi, x in rsi, returns double in xmm0.
 */
.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    /* rdi = n, rsi = x */
    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = largest multiple of 4 <= n */
    vxorpd  %ymm0, %ymm0, %ymm0 /* ymm0 = 0 (vector accumulator) */
    xor     rcx, rcx            /* rcx = element index i = 0 */

.Lvec_loop:
    cmp     rcx, rax
    jge     .Lvec_done          /* if i >= n_vec exit vector loop */

    vmovupd (%rsi,%rcx,8), %ymm1    /* load 4 doubles (unaligned) */
    vmulpd  %ymm1, %ymm1, %ymm1     /* square each element */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate squares */
    add     $4, rcx
    jmp     .Lvec_loop

.Lvec_done:
    /* Reduce ymm0 (4 lanes) to xmm0 low lane */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper 128 bits of ymm0 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add upper to lower */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add -> low lane holds sum */

    /* Scalar tail loop for remaining elements (i from n_vec to n-1) */
    cmp     rcx, rdi
    jge     .Lscalar_done

.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1    /* load x[i] */
    mulsd   %xmm1, %xmm1            /* square */
    addsd   %xmm1, %xmm0            /* accumulate */
    inc     rcx
    cmp     rcx, rdi
    jl      .Lscalar_loop

.Lscalar_done:
    sqrtsd  %xmm0, %xmm0            /* sqrt of sum */
    vzeroupper                      /* clean upper YMM state for ABI */
    ret

.size nrm2, .-nrm2
