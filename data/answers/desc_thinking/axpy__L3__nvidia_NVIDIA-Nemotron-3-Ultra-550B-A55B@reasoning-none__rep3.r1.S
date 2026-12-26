/*
 * axpy: y += a * x
 * void axpy(long n, double a, const double *x, double *y)
 * System V AMD64 ABI:
 *   rdi = n (long)
 *   rsi = a (double, in xmm0)
 *   rdx = x (const double *)
 *   rcx = y (double *)
 * Returns: void
 */
.text
.globl axpy
.p2align 4
axpy:
    /* a is in xmm0, broadcast to ymm0 for AVX2 */
    vbroadcastsd %xmm0, %ymm0          # ymm0 = {a, a, a, a}

    /* Check if we can use vectorized loop (n >= 4) */
    cmp $4, %rdi
    jl  .L_scalar_loop

    /* Align y to 32 bytes if not already aligned */
    mov %rcx, %r8                      # r8 = y
    mov %rcx, %r9
    and $31, %r9                       # r9 = y % 32
    test %r9, %r9
    jz  .L_aligned_main

    /* Misaligned: process 1-3 elements to align y */
    sub %r9, %r9
    shr $3, %r9                        # r9 = bytes to next 32B boundary / 8 (elements)
    cmp %rdi, %r9
    cmova %rdi, %r9                    # r9 = min(elements_to_align, n)

.L_align_loop:
    test %r9, %r9
    jz  .L_aligned_main
    vmovsd (%rdx), %xmm1               # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1         # a * x[i]
    vaddsd (%rcx), %xmm1, %xmm1        # y[i] + a*x[i]
    vmovsd %xmm1, (%rcx)               # store y[i]
    add $8, %rdx
    add $8, %rcx
    dec %r9
    sub $1, %rdi
    jnz .L_align_loop

.L_aligned_main:
    /* Main vectorized loop: process 4 elements per iteration */
    cmp $4, %rdi
    jl  .L_scalar_loop

.L_vec_loop:
    vmovapd (%rdx), %ymm1              # load 4 doubles from x (aligned)
    vfmadd231pd %ymm0, %ymm1, %ymm1    # ymm1 = a*x + y
    vmovapd %ymm1, (%rcx)              # store y
    add $32, %rdx
    add $32, %rcx
    sub $4, %rdi
    cmp $4, %rdi
    jge .L_vec_loop

    /* Handle remainder (n % 4) */
    test %rdi, %rdi
    jz  .L_done

.L_scalar_loop:
    vmovsd (%rdx), %xmm1               # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1         # a * x[i]
    vaddsd (%rcx), %xmm1, %xmm1        # y[i] + a*x[i]
    vmovsd %xmm1, (%rcx)               # store y[i]
    add $8, %rdx
    add $8, %rcx
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    vzeroupper                         # clean upper YMM state for SSE callers
    ret
