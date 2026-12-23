.globl mvt
mvt:
    /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
    testq %rdi, %rdi
    jle .Lreturn

    pushq %r12                /* save callee-saved register */

    /* compute rax = n & -4 (number of vector iterations) */
    movq %rdi, %rax
    andq $-4, %rax

    /* main loop over rows */
    xorl %r10d, %r10d        /* i = 0 */
.Lrow_loop:
    cmpq %rdi, %r10
    jge .Ldone

    /* broadcast y_2[i] to ymm3 */
    vbroadcastsd (%r8,%r10,8), %ymm3

    /* initialize ymm2 = 0 */
    vxorpd %ymm2, %ymm2, %ymm2

    /* vector columns j=0..(rax-1) */
    xorl %r11d, %r11d        /* j = 0 */
    cmpq %rax, %r11
    jge .Lscalar_start

.Lvector_loop:
    /* load A[i][j..j+3] into ymm4 */
    vmovupd (%r9,%r11,8), %ymm4

    /* load y_1[j..j+3] into ymm5 */
    vmovupd (%rcx,%r11,8), %ymm5

    /* ymm2 += A * y_1 */
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    /* load x2[j..j+3] */
    vmovupd (%rdx,%r11,8), %ymm5

    /* x2 += A * y_2[i] (broadcast y_2[i] in ymm3) */
    vmulpd %ymm3, %ymm4, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5

    /* store back */
    vmovupd %ymm5, (%rdx,%r11,8)

    /* next j */
    addq $4, %r11
    cmpq %rax, %r11
    jl  .Lvector_loop

.Lscalar_start:
    /* reduce ymm2 -> sum (horizontal sum across 4 lanes) */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm0   /* add upper to lower */
    vhaddpd %xmm0, %xmm0, %xmm0  /* horizontal add low pair */
    vhaddpd %xmm0, %xmm0, %xmm0  /* horizontal add high pair */

    /* scalar tail loop: j = rax .. n-1 */
.Lscalar_loop:
    cmpq %rdi, %r11
    jge .Lrow_done

    /* load A[i][j] */
    movsd (%r9,%r11,8), %xmm4

    /* y_1[j] */
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0     /* sum += A*y1 */

    /* x2[j] += A * y_2[i] */
    movsd (%rdx,%r11,8), %xmm5
    movsd (%r9,%r11,8), %xmm6
    mulsd %xmm3, %xmm6     /* A * y2[i] */
    addsd %xmm6, %xmm5
    movsd %xmm5, (%rdx,%r11,8)

    /* next j */
    incq %r11
    jmp .Lscalar_loop

.Lrow_done:
    /* x1[i] += sum (sum is in xmm0) */
    movsd (%rsi,%r10,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%r10,8)

    /* advance row pointer A by 8*n */
    movq %rdi, %r12
    shlq $3, %r12         /* 8*n */
    addq %r12, %r9

    /* next i */
    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12              /* restore callee-saved register */
.Lreturn:
    ret
