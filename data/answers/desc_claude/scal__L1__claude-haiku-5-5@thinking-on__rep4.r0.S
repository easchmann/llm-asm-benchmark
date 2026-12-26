/* void scal(long n, double a, double *x)
 *
 * for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 ABI:
 *   rdi = n, xmm0 = a, rsi = x
 * Uses only caller-saved registers (rcx, xmm/ymm0-3).
 */

    .text
    .globl scal
    .type  scal, @function

scal:
    test    %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

    vbroadcastsd %xmm0, %ymm1       /* ymm1 = {a, a, a, a} (AVX2) */

    mov     %rdi, %rcx
    shr     $3, %rcx                /* rcx = n / 8 blocks of 8 doubles */
    jz      .Lrem

.Lloop8:
    vmovupd   (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm2,   (%rsi)
    vmovupd %ymm3, 32(%rsi)
    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop8

.Lrem:
    mov     %rdi, %rcx
    and     $7, %rcx                /* remaining n % 8 elements */
    jz      .Lend

.Lscalar:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2     /* xmm0 still holds a */
    vmovsd  %xmm2, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .Lscalar

.Lend:
    vzeroupper                      /* avoid AVX/SSE transition penalties */
.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
