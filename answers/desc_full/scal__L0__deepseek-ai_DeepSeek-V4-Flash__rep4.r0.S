/* scal: void scal(long n, double a, double *x) */
    .text
    .globl  scal
    .type   scal, @function

scal:
    /* System V: rdi = n, xmm0 = a, rsi = x */
    test    %rdi, %rdi            /* if n <= 0, return */
    jle     .done

    /* If n is small (<= 4), use scalar loop */
    cmp     $4, %rdi
    jle     .scalar_loop

    /* Vectorized path using AVX (8 doubles at a time) */
    mov     %rdi, %rax            /* copy n */
    and     $-8, %rax             /* vector count = n & ~7 */
    je      .scalar_loop          /* if < 8 elements, go scalar */

    vbroadcastsd   %xmm0, %ymm1   /* broadcast a into ymm1 */
    xor     %ecx, %ecx            /* i = 0 */

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm0  /* load 8 doubles */
    vmulpd  %ymm1, %ymm0, %ymm0   /* multiply by a */
    vmovupd %ymm0, (%rsi,%rcx,8)  /* store back */
    add     $8, %rcx              /* i += 8 */
    cmp     %rax, %rcx
    jl      .Lvector_loop

    /* Handle remaining elements (n % 8) */
    mov     %rdi, %rdx
    and     $7, %rdx
    jz      .done

    /* Scalar loop for tail */
.scalar_tail:
    movsd   (%rsi,%rcx,8), %xmm0
    mulsd   %xmm1, %xmm0          /* multiply low scalar */
    movsd   %xmm0, (%rsi,%rcx,8)
    inc     %rcx
    dec     %rdx
    jnz     .scalar_tail
    jmp     .done

.scalar_loop:
    xor     %ecx, %ecx
.Lscalar:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1          /* x[i] *= a */
    movsd   %xmm1, (%rsi,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar

.done:
    vzeroupper                    /* clear upper YMM state */
    ret
    .size   scal, .-scal
