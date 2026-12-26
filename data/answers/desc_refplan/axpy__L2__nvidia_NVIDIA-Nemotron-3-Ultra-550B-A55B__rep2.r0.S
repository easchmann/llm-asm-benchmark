/* axpy.S - AVX2 implementation of y = a*x + y */
/* System V AMD64 ABI: rdi=n, rsi=x, rdx=y, xmm0=a */

.section .text
.globl axpy
.type axpy, @function

axpy:
    /* n is in rdi, x in rsi, y in rdx, a in xmm0 */
    mov     %rdi, %rax            /* rax = n */
    and     $-4, %rax             /* rax = n & -4 (round down to multiple of 4) */
    xor     %rcx, %rcx            /* rcx = i = 0 */

    /* Broadcast scalar a (in xmm0) to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

.Lvec_loop:
    cmp     %rax, %rcx            /* if i >= n_vec_end */
    jge     .Lscalar_loop         /* jump to scalar cleanup */

    /* Load 4 doubles from x (unaligned) */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* Multiply by a */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Add y */
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1
    /* Store back to y */
    vmovupd %ymm1, (%rdx,%rcx,8)

    add     $4, %rcx              /* i += 4 */
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %rcx            /* if i >= n */
    jge     .Ldone                /* finished */

    /* Scalar multiply-add for remainder elements */
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1   /* xmm1 = a * x[i] */
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1   /* xmm1 += y[i] */
    vmovsd  %xmm1, (%rdx,%rcx,8)          /* y[i] = xmm1 */

    inc     %rcx                  /* i += 1 */
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper                    /* Clean upper YMM state for SSE callers */
    ret

.size axpy, .-axpy
