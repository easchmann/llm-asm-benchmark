/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = x
 *   rdx = y
 *   xmm0 = a
 *
 * y[i] = y[i] + a * x[i] for i = 0..n-1
 */

    .globl axpy
    .text
    .p2align 4
axpy:
    mov     rax, rdi              /* rax = n */
    and     rax, -4               /* rax = n & -4 (multiple of 4, end of vector part) */
    test    rax, rax
    jz      Lscalar_start         /* if no vector part, skip to scalar */

    mov     rcx, rsi              /* rcx = pointer to x (current x position) */
    mov     rsi, rdx              /* rsi = pointer to y (current y position) */

    vmovddup ymm0, xmm0           /* ymm0 = [a, a, a, a] broadcast */

Lvec_loop:
    vmulpd   ymm1, YMMWORD PTR [rcx], ymm0   /* ymm1 = x[i..i+3] * a */
    vaddpd   ymm1, YMMWORD PTR [rsi], ymm1   /* ymm1 = y[i..i+3] + ymm1 */
    vmovupd  YMMWORD PTR [rsi], ymm1          /* store back to y[i..i+3] */
    add      rcx, 32                    /* advance x by 4 doubles (32 bytes) */
    add      rsi, 32                    /* advance y by 4 doubles (32 bytes) */
    sub      rax, 4                     /* decrement index by 4 */
    cmp      rax, 4
    jae      Lvec_loop

Lscalar_start:
    /* rax now contains (n mod 4) remaining elements to process scalarly */
    /* rcx points to x + 8*(n - n%4), rsi points to y + 8*(n - n%4) */
    /* We need to process the remaining n%4 elements starting from index rax_old = n - (n%4) */
    /* Actually, let's think again: after the vector loop, rcx and rsi have been advanced by 32*(n/4) bytes */
    /* which is exactly 8*(n - n%4) bytes. So rcx = x + 8*(n%4 complement)... wait */
    /* Let me reconsider: rax was n rounded down. The loop ran rax/4 times, each advancing 32 bytes. */
    /* So total advance = (n & -4) / 4 * 32 = (n & -4) * 8 bytes. */
    /* So rcx = original_x + (n & -4) * 8, rsi = original_y + (n & -4) * 8. */
    /* The remaining elements start at index (n & -4), count = n - (n & -4) = n % 4. */
    /* We need to use the original n for the scalar loop count. But we overwrote rdi? No, rdi is still n. */
    /* Let's use rdi as the remaining count. */
    
    /* Compute remaining count: n % 4 */
    mov     rax, rdi
    and     rax, 3                  /* rax = n % 4 */
    test    rax, rax
    jz      Ldone

Lscalar_loop:
    vmulsd   ymm1, YMMWORD PTR [rcx], ymm0
    vaddsd   ymm1, YMMWORD PTR [rsi], ymm1
    vmovsd   YMMWORD PTR [rsi], ymm1
    add      rcx, 8
    add      rsi, 8
    dec      rax
    jnz      Lscalar_loop

Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",%progbits
