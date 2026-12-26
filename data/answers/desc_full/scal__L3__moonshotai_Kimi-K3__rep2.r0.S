/* scal: multiply every element of x by a, in place.
 *
 *   void scal(long n, double a, double *x)
 *
 * System V ABI:
 *   n  -> %rdi
 *   a  -> %xmm0
 *   x  -> %rsi
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    testq   %rdi, %rdi
    jle     .Lret
    vbroadcastsd %xmm0, %ymm1     # ymm1 = {a, a, a, a}
    movq    %rsi, %rax            # rax = current pointer

    # Main loop: 16 doubles per iteration (4 x ymm)
    movq    %rdi, %rcx
    shrq    $4, %rcx
    je      .Ltail4
.Lloop16:
    vmovupd (%rax),     %ymm0
    vmovupd 32(%rax),   %ymm2
    vmovupd 64(%rax),   %ymm3
    vmovupd 96(%rax),   %ymm4
    vmulpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm0, (%rax)
    vmovupd %ymm2, 32(%rax)
    vmovupd %ymm3, 64(%rax)
    vmovupd %ymm4, 96(%rax)
    addq    $128, %rax
    decq    %rcx
    jne     .Lloop16

.Ltail4:
    # Remaining full groups of 4 doubles
    movq    %rdi, %rcx
    andq    $15, %rcx
    shrq    $2, %rcx
    je      .Ltail1_check
.Lloop4:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jne     .Lloop4

.Ltail1_check:
    # Remaining 0..3 scalar elements
    movq    %rdi, %rcx
    andq    $3, %rcx
    je      .Lepi
.Lloop1:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0   # low lane of ymm1 holds a
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lloop1

.Lepi:
    vzeroupper
.Lret:
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
