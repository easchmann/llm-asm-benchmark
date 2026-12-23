/* axpy: y[i] = a * x[i] + y[i] for i in [0, n) */
/* System V x86-64: rdi=n, rsi=x, rdx=y, xmm0=a */

.text
.globl axpy
.type axpy, @function

axpy:
    /* n = rdi, x = rsi, y = rdx, a = xmm0 */

    /* Broadcast a to all four YMM lanes */
    vmulpd  xmm0, xmm0, ymm0   /* ymm0 = a broadcast (all lanes) */
    vmovapd ymm0, ymm0          /* ensure ymm0 is in YMM form */

    /* Save n for the scalar tail loop */
    movq    rdi, rcx            /* rcx = n (end of scalar loop) */

    /* Compute number of elements that are a multiple of 4 */
    andq    rax, rdi            /* rax = n & -4? No, let's do it properly */

    /* Actually, let's use a cleaner approach: */
    /* rax = n, then round down to multiple of 4 */
    movq    rax, rdi            /* rax = n */
    andq    rax, -4             /* rax = n & ~3 = floor(n/4)*4 */

    /* Vector loop: process 4 doubles at a time using AVX */
    /* Base pointers: rsi = x, rdx = y */
    /* We'll use rdi as the loop counter (number of elements processed) */
    xorq    rdi, rdi            /* i = 0 */

    vec_loop:
    cmpq    rdi, rax
    jge     vec_done

    /* Load x[i..i+3] into ymm1 */
    vmovupd ymm1, 0(rsi, rdi, 8)

    /* Multiply by a: ymm1 = x[i..i+3] * a */
    vmulpd  ymm1, ymm1, ymm0

    /* Load y[i..i+3] into ymm2 and add */
    vmovupd ymm2, 0(rdx, rdi, 8)
    vaddpd  ymm1, ymm1, ymm2

    /* Store result back to y[i..i+3] */
    vmovupd 0(rdx, rdi, 8), ymm1

    /* Advance by 4 elements */
    addq    $4, rdi
    jmp     vec_loop

vec_done:
    /* Scalar tail loop for remaining elements */
    /* rdi is now equal to rax (multiple of 4), we need to process up to n (in rcx) */
    xorq    rax, rax            /* rax = 0, will use as offset for scalar loop */

    scalar_loop:
    cmpq    rdi, rcx            /* rdi = current index, rcx = n */
    jge     scalar_done

    /* y[i] = y[i] + a * x[i] */
    movq    rax, rdi            /* rax = i */

    /* Load x[i] */
    vmovsd  xmm1, 0(rsi, rax, 8)

    /* Multiply by a (xmm0 has a in low lane) */
    vmulsd  xmm1, xmm1, xmm0

    /* Load y[i] and add */
    vmovsd  xmm2, 0(rdx, rax, 8)
    vaddsd  xmm1, xmm1, xmm2

    /* Store back to y[i] */
    vmovsd  0(rdx, rax, 8), xmm1

    addq    $1, rdi
    jmp     scalar_loop

scalar_done:
    vzeroupper
    ret

.size axpy, .-axpy
