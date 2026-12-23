/* axpy: y[i] = a * x[i] + y[i] for i in [0, n) */
/* System V x86-64: rdi=n, rsi=x, rdx=y, xmm0=a */

.text
.globl axpy
.type axpy, @function

axpy:
    /* n = rdi, x = rsi, y = rdx, a in xmm0 */

    /* Broadcast a to all four YMM lanes */
    /* vinsertf128 ymm0, ymm0, xmm0, 1 */
    vinsertf128 $1, %xmm0, %xmm0, %ymm0
    /* Now ymm0 has a in all 4 lanes */

    /* Save n for the scalar tail loop */
    movq    %rdi, %rcx            /* rcx = n (end of scalar loop) */

    /* Compute number of elements that are a multiple of 4 */
    movq    %rdi, %rax            /* rax = n */
    andq    $-4, %rax             /* rax = n & ~3 = floor(n/4)*4 */

    /* Vector loop: process 4 doubles at a time using AVX */
    /* Base pointers: rsi = x, rdx = y */
    /* We'll use rdi as the loop counter (number of elements processed) */
    xorl    %edi, %edi            /* i = 0 */

vec_loop:
    cmpq    %rax, %rdi
    jge     vec_done

    /* Load x[i..i+3] into ymm1 */
    vmovupd (%rsi, %rdi, 8), %ymm1

    /* Multiply by a: ymm1 = x[i..i+3] * a */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* Load y[i..i+3] into ymm2 and add */
    vmovupd (%rdx, %rdi, 8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    /* Store result back to y[i..i+3] */
    vmovupd %ymm1, (%rdx, %rdi, 8)

    /* Advance by 4 elements */
    addq    $4, %rdi
    jmp     vec_loop

vec_done:
    /* Scalar tail loop for remaining elements */
    /* rdi is now equal to rax (multiple of 4), we need to process up to n (in rcx) */
scalar_loop:
    cmpq    %rcx, %rdi            /* rdi = current index, rcx = n */
    jge     scalar_done

    /* Load x[rdi] */
    vmovsd  (%rsi, %rdi, 8), %xmm1

    /* Multiply by a (xmm0 has a in low lane) */
    vmulsd  %xmm0, %xmm1, %xmm1

    /* Load y[rdi] and add */
    vmovsd  (%rdx, %rdi, 8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    /* Store back to y[rdi] */
    vmovsd  %xmm1, (%rdx, %rdi, 8)

    addq    $1, %rdi
    jmp     scalar_loop

scalar_done:
    vzeroupper
    ret

.size axpy, .-axpy
