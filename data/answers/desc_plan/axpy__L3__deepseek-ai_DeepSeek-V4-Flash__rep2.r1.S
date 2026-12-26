/* axpy: y[i] += a * x[i] for i = 0..n-1 */
.globl axpy
axpy:
    testq %rdi, %rdi
    jle .Ldone                  /* if n <= 0, return */

    movq %rdi, %r8              /* r8 = i = 0 */
    xorl %r8d, %r8d

    /* Broadcast a into all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* ---- Main AVX loop: 4 doubles per iteration ---- */
    movq %rdi, %r9
    andq $-4, %r9               /* r9 = n - (n % 4) */
    testq %r9, %r9
    je .Ltail_quad               /* if less than 4 elements, skip */

.Lavx_loop:
    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2  /* ymm2 = ymm0*ymm1 + ymm2 */
    vmovupd %ymm2, (%rdx,%r8,8)
    addq $4, %r8
    cmpq %r9, %r8
    jb .Lavx_loop

    vzeroupper

.Ltail_quad:
    /* ---- SSE tail: 2 doubles per iteration ---- */
    movq %rdi, %r9
    andq $-2, %r9               /* r9 = n - (n % 2) */
    movq %r8, %r10
    andq $-2, %r10              /* next multiple of 2 after main loop */
    cmpq %r10, %r9
    je .Ltail_one               /* if no 2-element block */

    /* Use scalar a from xmm0 (lower 64 bits) for SSE */
    movq %r8, %r11              /* save current index */
    .Lsse_loop:
    movupd (%rsi,%r8,8), %xmm1
    movupd (%rdx,%r8,8), %xmm2
    mulpd %xmm0, %xmm1          /* multiply both lanes by a */
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rdx,%r8,8)
    addq $2, %r8
    cmpq %r9, %r8
    jb .Lsse_loop

.Ltail_one:
    /* ---- Scalar tail: 1 element ---- */
    cmpq %rdi, %r8
    jae .Ldone
    movsd (%rsi,%r8,8), %xmm1
    movsd (%rdx,%r8,8), %xmm2
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%r8,8)

.Ldone:
    ret
