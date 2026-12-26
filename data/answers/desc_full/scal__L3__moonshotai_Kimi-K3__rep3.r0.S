/* void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   rdi  = n   (number of elements, n >= 1)
 *   xmm0 = a   (scalar multiplier)
 *   rsi  = x   (pointer to n doubles, updated in place)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1.
 *
 * Uses AVX (4 doubles per ymm register) with a 16-element unrolled
 * main loop, a 4-element vector remainder loop, and a scalar tail.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    test    %rdi, %rdi
    jle     .Ldone              /* nothing to do if n <= 0 */

    vbroadcastsd %xmm0, %ymm1   /* ymm1 = { a, a, a, a } */
    mov     %rsi, %rdx          /* rdx = walking pointer into x */

    /* Main loop: 16 doubles (4 ymm registers) per iteration. */
    mov     %rdi, %rcx
    shr     $4, %rcx            /* rcx = n / 16 */
    je      .Lvec4_setup
    mov     %rcx, %rax
    shl     $7, %rax            /* rax = (n/16) * 128 bytes */
    lea     (%rsi,%rax), %r8    /* r8 = end of 16-element block region */
.Lloop16:
    vmovupd   (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmovupd 64(%rdx), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm2,   (%rdx)
    vmovupd %ymm3, 32(%rdx)
    vmovupd %ymm4, 64(%rdx)
    vmovupd %ymm5, 96(%rdx)
    add     $128, %rdx
    cmp     %r8, %rdx
    jne     .Lloop16

    /* Remaining whole 4-element vectors (0..3 of them). */
.Lvec4_setup:
    mov     %rdi, %rcx
    shr     $2, %rcx
    and     $3, %rcx            /* rcx = (n % 16) / 4 */
    je      .Ltail_setup
.Lloop4:
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    add     $32, %rdx
    sub     $1, %rcx
    jne     .Lloop4

    /* Scalar tail: 0..3 leftover elements. */
.Ltail_setup:
    and     $3, %rdi            /* rdi = n % 4 */
    je      .Lfinish
.Ltail:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    add     $8, %rdx
    sub     $1, %rdi
    jne     .Ltail

.Lfinish:
    vzeroupper                  /* avoid AVX/SSE transition penalty */
.Ldone:
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
