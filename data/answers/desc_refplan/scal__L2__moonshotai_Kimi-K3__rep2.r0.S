    .text
    .globl  scal
    .type   scal, @function
scal:
    /* rdi = n, rsi = x, xmm0 = a */
    vbroadcastsd %xmm0, %ymm0        /* ymm0 = [a, a, a, a] */
    movq    %rdi, %rax
    andq    $-4, %rax                /* rax = n & -4: end of vector part */
    xorl    %ecx, %ecx               /* i = 0 */

    /* Vector loop: process 4 doubles per iteration */
.Lscal_vec:
    cmpq    %rax, %rcx
    jge     .Lscal_tail
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lscal_vec

    /* Scalar loop: remaining n & 3 elements */
.Lscal_tail:
    cmpq    %rdi, %rcx
    jge     .Lscal_done
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1      /* xmm1 = x[i] * a */
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lscal_tail

.Lscal_done:
    vzeroupper
    ret
    .size   scal, .-scal
