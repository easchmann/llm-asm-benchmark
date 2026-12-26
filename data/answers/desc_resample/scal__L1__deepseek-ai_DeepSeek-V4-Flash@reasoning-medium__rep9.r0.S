/* scal: void scal(long n, double a, double *x)
 * x[i] = a * x[i] for i in [0, n)
 * Uses AVX2 for 4-wide vectorization, scalar tail for remainder.
 * System V AMD64 calling convention.
 */
    .text
    .globl scal
    .type scal, @function

scal:
    /* rdi = n, xmm0 = a, rsi = x */
    mov %rdi, %rcx          /* rcx = n */
    test %rcx, %rcx
    jle .Ldone              /* if n <= 0, return (n >= 1 per spec) */

    /* Broadcast a to all 4 lanes of ymm0 */
    vpbroadcastq %xmm0, %ymm0

    /* Prepare vector count: rdx = n/4, rcx = n%4 */
    mov %rcx, %rdx
    shr $2, %rdx            /* rdx = n/4 */
    and $3, %ecx            /* rcx = n%4 */

    xor %eax, %eax          /* i = 0 (as 64-bit index) */

    /* If vector count is zero, go directly to scalar tail */
    test %rdx, %rdx
    jz .Ltail

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   /* load 4 doubles */
    vmulpd %ymm0, %ymm1, %ymm1     /* multiply by a */
    vmovupd %ymm1, (%rsi,%rax,8)   /* store 4 doubles */
    add $4, %rax
    dec %rdx
    jnz .Lvector_loop

.Ltail:
    test %ecx, %ecx
    jz .Ldone

.Lscalar_loop:
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    dec %ecx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper              /* avoid SSE/AVX transition penalty */
    ret
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
