/* call-id: 990819 */
/* void scal(long n, double a, double *x)
 *   rdi = n, xmm0 = a, rsi = x
 * Multiplies every element of x by a, in place.
 */

    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Ldone                      /* n < 1: nothing to do */

    vbroadcastsd %xmm0, %ymm1           /* ymm1 = { a, a, a, a } */
    xorq    %rax, %rax                  /* index i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Lblk4
.L16:
    vmulpd    (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2,   (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .L16

    /* ---- 4 doubles per iteration ---- */
.Lblk4:
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Ltail
.L4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .L4

    /* ---- scalar tail (0..3 elements) ---- */
.Ltail:
    cmpq    %rdi, %rax
    jae     .Lend
.L1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L1

.Lend:
    vzeroupper
.Ldone:
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
