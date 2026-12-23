.globl scal
.type scal, @function
scal:
    /* Arguments (System V AMD64 ABI):
       rdi = n (long)
       xmm0 = a (double)
       rsi = x (double *)
    */
    testq   %rdi, %rdi
    jle     .Lend

    /* Broadcast scalar 'a' to all lanes of a YMM register (AVX2) */
    vbroadcastsd %xmm0, %ymm0

    /* Use rcx as index, process 4 doubles (256-bit) per iteration */
    xorq    %rcx, %rcx
.Lvector_loop:
    cmpq    %rdi, %rcx
    jae     .Lscalar_loop

    /* Check if at least 4 elements remain */
    leaq    4(%rcx), %rdx
    cmpq    %rdi, %rdx
    ja      .Lscalar_loop

    /* Load 4 doubles from x[rcx] */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* Multiply by broadcasted 'a' */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store back to x[rcx] */
    vmovupd %ymm1, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    /* Handle remaining 0-3 elements with scalar SSE2 */
    cmpq    %rdi, %rcx
    jae     .Lend

    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
