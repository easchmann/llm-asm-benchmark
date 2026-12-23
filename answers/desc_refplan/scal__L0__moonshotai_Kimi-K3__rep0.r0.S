/* void scal(long n, double a, double *x)
 * SysV: n = rdi, x = rsi, a = xmm0
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    vbroadcastsd %xmm0, %ymm0     # ymm0 = {a, a, a, a}
    movq    %rdi, %rax
    andq    $-4, %rax             # rax = n & -4: end of vector part
    xorl    %ecx, %ecx            # i = 0

    .p2align 4
.Lvec:
    cmpq    %rax, %rcx
    jge     .Ltail                # while (i < n & -4)
    vmovupd (%rsi,%rcx,8), %ymm1  # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)  # store x[i..i+3]
    addq    $4, %rcx
    jmp     .Lvec

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone                # while (i < n)
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1   # x[i] * a
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
