/*
 * void scal(long n, double a, double *x)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * System V AMD64 calling convention:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *
 * Uses AVX (unaligned 4-double vector operations) for the bulk of the
 * array and scalar operations for the remainder (n % 4 elements).
 */

    .text

    .globl scal
    .type   scal, @function
scal:
    /* rdi = n, xmm0 = a (low lane), rsi = x                    */
    /* Broadcast a into all lanes of ymm0 for vector multiplies */
    vbroadcastsd    %xmm0, %ymm0

    movq    %rdi, %rax      /* rax = remaining element count      */
    movq    %rsi, %rdx      /* rdx = current pointer into x       */

    .p2align 4
.Lvector_loop:
    cmpl    $4, %eax        /* while (remaining >= 4)             */
    jl  .Lremainder
    vmovupd (%rdx), %ymm1       /* load 4 doubles                 */
    vmulpd  %ymm0, %ymm1, %ymm1 /* multiply by a                  */
    vmovupd %ymm1, (%rdx)       /* store back                     */
    addq    $32, %rdx           /* advance pointer by 4 doubles   */
    subl    $4, %eax            /* remaining -= 4                 */
    jmp .Lvector_loop

.Lremainder:
    testl   %eax, %eax
    jz  .Ldone

    .p2align 4
.Lscalar_loop:
    vmulsd  (%rdx), %xmm0, %xmm1    /* xmm1 = a * x[i] (low lane) */
    vmovsd  %xmm1, (%rdx)           /* store x[i]                 */
    addq    $8, %rdx
    decl    %eax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper          /* clear upper YMM state before returning */
    ret

    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
