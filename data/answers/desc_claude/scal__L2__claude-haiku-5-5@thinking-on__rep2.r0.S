/* void scal(long n, double a, double *x)
 * x[i] = a * x[i] for i in [0, n)
 *
 * Arguments (System V AMD64):
 *   rdi = n, xmm0 = a, rsi = x
 */

    .text
    .globl scal
    .type  scal, @function

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a, a, a, a}

    xorl    %eax, %eax             # i = 0

    # 16-element blocks
    movq    %rdi, %r8
    andq    $-16, %r8              # r8 = n & ~15
.Lloop16:
    cmpq    %r8, %rax
    jae     .Lloop4_setup
    vmovupd   (%rsi,%rax,8), %ymm1
    vmovupd 32(%rsi,%rax,8), %ymm2
    vmovupd 64(%rsi,%rax,8), %ymm3
    vmovupd 96(%rsi,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm1,   (%rsi,%rax,8)
    vmovupd %ymm2, 32(%rsi,%rax,8)
    vmovupd %ymm3, 64(%rsi,%rax,8)
    vmovupd %ymm4, 96(%rsi,%rax,8)
    addq    $16, %rax
    jmp     .Lloop16

    # 4-element blocks
.Lloop4_setup:
    movq    %rdi, %r8
    andq    $-4, %r8               # r8 = n & ~3
.Lloop4:
    cmpq    %r8, %rax
    jae     .Lscalar_setup
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lloop4

    # remaining elements (0..3)
.Lscalar_setup:
.Lscalar:
    cmpq    %rdi, %rax
    jae     .Ldone_vzero
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .Lscalar

.Ldone_vzero:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
