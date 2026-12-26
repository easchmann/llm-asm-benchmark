        .text
        .globl  scal
        .type   scal, @function
        .align  16
scal:
        /* System V: n = %rdi, x = %rsi, a = %xmm0 */
        vbroadcastsd %xmm0, %ymm0       /* ymm0 = a,a,a,a ; low lane is still a */

        xorl    %ecx, %ecx              /* i = 0 (32-bit op zero-extends to %rcx) */
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : end of the vector part */

        cmpq    %rax, %rcx
        jge     .Lscalar

.Lvector:
        vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1     /* load x[i..i+3] * a */
        vmovupd %ymm1, (%rsi,%rcx,8)            /* store x[i..i+3]    */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jl      .Lvector

.Lscalar:
        cmpq    %rdi, %rcx
        jge     .Ldone

.Lscalar_loop:
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1     /* xmm0 low lane == a */
        vmovsd  %xmm1, (%rsi,%rcx,8)
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jl      .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
