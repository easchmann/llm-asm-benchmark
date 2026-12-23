    .text
    .globl scal
    .type scal, @function
scal:
    /* rdi = n, rsi = x, xmm0 = a */
    xorl    %ecx, %ecx          /* i = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax           /* rax = n & ~3 (vector iteration count) */

    /* Broadcast a to all 4 lanes of ymm0 using AVX */
    vmovddup %xmm0, %xmm0       /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = [a,a,a,a] */

.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lscalar_done

    vmovupd (%rsi, %rcx, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rcx, 8)

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_done:
    /* scalar loop: process remaining 0-3 elements */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    movsd   (%rsi, %rcx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi, %rcx, 8)

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
