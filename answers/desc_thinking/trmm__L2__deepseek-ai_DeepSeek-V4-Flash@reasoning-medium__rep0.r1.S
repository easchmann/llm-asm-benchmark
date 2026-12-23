/* trmm: B = alpha * A^T * B */
.text
.globl trmm
.type trmm, @function

trmm:
    /* Save callee-saved registers we use. */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers. */
    movq %rdi, %r12        /* r12 = m */
    movq %rsi, %r13        /* r13 = n */
    movq %rdx, %r14        /* r14 = A */
    movq %rcx, %r15        /* r15 = B */
    vmovapd %xmm0, %xmm15  /* xmm15 = alpha (kept) */

    xorl %r10d, %r10d      /* i = 0 */

.Louter_loop:
    cmpq %r12, %r10
    jge .Ldone             /* if i >= m, finish */

    /* rbx = i * n */
    movq %r10, %rax
    imulq %r13, %rax
    movq %rax, %rbx

    xorl %r11d, %r11d      /* j = 0 */

.Lblock_loop:
    /* if (j + 4 <= n) */
    leaq 4(%r11), %rax
    cmpq %r13, %rax
    jg .Ltail

    /* Load B[i][j .. j+3] into ymm0 (accumulator) */
    leaq (%rbx,%r11), %rax
    shlq $3, %rax
    addq %r15, %rax
    vmovupd (%rax), %ymm0

    /* Inner loop over k = i+1 .. m-1 */
    leaq 1(%r10), %rcx     /* k = i+1 */
.Linner_loop:
    cmpq %r12, %rcx
    jge .Linner_done

    /* a = A[k][i] = A[k*m + i] */
    movq %rcx, %rax
    imulq %r12, %rax       /* k*m */
    addq %r10, %rax        /* + i */
    shlq $3, %rax
    addq %r14, %rax
    vbroadcastsd (%rax), %ymm1   /* broadcast A[k][i] */

    /* Load B[k][j .. j+3] */
    movq %rcx, %rax
    imulq %r13, %rax       /* k*n */
    addq %r11, %rax        /* + j */
    shlq $3, %rax
    addq %r15, %rax
    vmovupd (%rax), %ymm2

    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .Linner_loop

.Linner_done:
    /* Multiply by alpha */
    vbroadcastsd %xmm15, %ymm3
    vmulpd %ymm3, %ymm0, %ymm0

    /* Store result to B[i][j .. j+3] */
    leaq (%rbx,%r11), %rax
    shlq $3, %rax
    addq %r15, %rax
    vmovupd %ymm0, (%rax)

    addq $4, %r11
    jmp .Lblock_loop

.Ltail:
    cmpq %r13, %r11
    jge .Lnext_i

.Lscalar_loop:
    /* sum = B[i][j] */
    leaq (%rbx,%r11), %rax
    shlq $3, %rax
    addq %r15, %rax
    vmovsd (%rax), %xmm0

    /* scalar inner loop over k */
    leaq 1(%r10), %rcx   /* k = i+1 */
.Lscalar_inner:
    cmpq %r12, %rcx
    jge .Lscalar_done

    /* a = A[k*m + i] */
    movq %rcx, %rax
    imulq %r12, %rax
    addq %r10, %rax
    shlq $3, %rax
    addq %r14, %rax
    vmovsd (%rax), %xmm1

    /* b = B[k*n + j] */
    movq %rcx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    shlq $3, %rax
    addq %r15, %rax
    vmovsd (%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .Lscalar_inner

.Lscalar_done:
    vmulsd %xmm15, %xmm0, %xmm0
    leaq (%rbx,%r11), %rax
    shlq $3, %rax
    addq %r15, %rax
    vmovsd %xmm0, (%rax)

    incq %r11
    jmp .Ltail

.Lnext_i:
    incq %r10
    jmp .Louter_loop

.Ldone:
    /* Restore callee-saved registers. */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size trmm, .-trmm
