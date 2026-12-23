/* axpy: y[i] = a * x[i] + y[i] for i in [0, n) */
/* System V x86-64: rdi=n, rsi=x, rdx=y, xmm0=a */

.text
.globl axpy
.type axpy, @function

axpy:
    /* n = rdi, x = rsi, y = rdx, a in xmm0 */

    /* Broadcast a to all four YMM lanes */
    /* Use vmulpd with ymm operands: ymm0 = xmm0 * xmm0 broadcasts a */
    vmulpd  ymm0, xmm0, xmm0   /* ymm0 = a broadcast to all 4 lanes */

    /* Save n for the scalar tail loop */
    mov     rdi, rcx            /* rcx = n (end of scalar loop) */

    /* Compute number of elements that are a multiple of 4 */
    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n & ~3 = floor(n/4)*4 */

    /* Vector loop: process 4 doubles at a time using AVX */
    /* Base pointers: rsi = x, rdx = y */
    /* We'll use rdi as the loop counter (number of elements processed) */
    xor     rdi, rdi            /* i = 0 */

vec_loop:
    cmp     rdi, rax
    jge     vec_done

    /* Load x[i..i+3] into ymm1 */
    vmovupd ymm1, (rsi, rdi, 8)

    /* Multiply by a: ymm1 = x[i..i+3] * a */
    vmulpd  ymm1, ymm1, ymm0

    /* Load y[i..i+3] into ymm2 and add */
    vmovupd ymm2, (rdx, rdi, 8)
    vaddpd  ymm1, ymm1, ymm2

    /* Store result back to y[i..i+3] */
    vmovupd (rdx, rdi, 8), ymm1

    /* Advance by 4 elements */
    add     rdi, 4
    jmp     vec_loop

vec_done:
    /* Scalar tail loop for remaining elements */
    /* rdi is now equal to rax (multiple of 4), we need to process up to n (in rcx) */
    scalar_loop:
    cmp     rdi, rcx            /* rdi = current index, rcx = n */
    jge     scalar_done

    /* Load x[rdi] */
    vmovsd  xmm1, (rsi, rdi, 8)

    /* Multiply by a (xmm0 has a in low lane) */
    vmulsd  xmm1, xmm1, xmm0

    /* Load y[rdi] and add */
    vmovsd  xmm2, (rdx, rdi, 8)
    vaddsd  xmm1, xmm1, xmm2

    /* Store back to y[rdi] */
    vmovsd  (rdx, rdi, 8), xmm1

    add     rdi, 1
    jmp     scalar_loop

scalar_done:
    vzeroupper
    ret

.size axpy, .-axpy
