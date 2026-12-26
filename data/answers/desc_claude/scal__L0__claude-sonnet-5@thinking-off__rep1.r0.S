.globl scal
.text
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = [a,a,a,a] */

    movq    %rdi, %rax
    xorq    %rcx, %rcx             /* index */

    /* process in chunks of 4 doubles with AVX */
    movq    %rax, %rdx
    shrq    $2, %rdx                /* number of 4-wide iterations */
    testq   %rdx, %rdx
    jz      .Ltail_setup

.Lavx_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    decq    %rdx
    jnz     .Lavx_loop

.Ltail_setup:
    /* handle remaining elements (0-3) with scalar SSE2 */
    vzeroupper
.Ltail_loop:
    cmpq    %rax, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    ret
