/* mm2 function: computes tmp = alpha * A * B, then D = beta * D + tmp * C */
.globl mm2

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    /* Save integer parameters in callee-saved registers */
    movq %rdi, %r12       /* ni */
    movq %rsi, %r13       /* nj */
    movq %rdx, %r14       /* nk */
    movq %rcx, %r15       /* nl */

    /* Preserve alpha and beta in XMM4, XMM5 */
    movsd %xmm0, %xmm4    /* alpha */
    movsd %xmm1, %xmm5    /* beta */

    /* Load pointers from stack */
    movq 16(%rbp), %r8    /* tmp */
    movq 24(%rbp), %r9    /* A */
    movq 32(%rbp), %rdi   /* B */
    movq 40(%rbp), %rsi   /* C */
    movq 48(%rbp), %rdx   /* D */

    /* Save C and D on stack for later use */
    movq %rsi, -48(%rbp)
    movq %rdx, -56(%rbp)

    /* ------------------------------------------------------------
       Part 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
       ------------------------------------------------------------ */
    xorl %ebx, %ebx       /* i = 0 */
.Li_loop1:
    cmpq %r12, %rbx
    jge .Lend_loop1

    xorl %ecx, %ecx       /* j = 0 */
.Lj_loop1:
    cmpq %r13, %rcx
    jge .Lend_j_loop1

    xorpd %xmm2, %xmm2    /* sum = 0 */

    xorl %r10d, %r10d     /* k = 0 */
.Lk_loop1:
    cmpq %r14, %r10
    jge .Lend_k_loop1

    /* Load A[i][k] */
    movq %rbx, %rax
    imulq %r14, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq %r9, %r11
    addq %rax, %r11
    movsd (%r11), %xmm0

    /* Load B[k][j] */
    movq %r10, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rdi, %r11
    addq %rax, %r11
    movsd (%r11), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %r10
    jmp .Lk_loop1
.Lend_k_loop1:

    /* tmp[i][j] = alpha * sum */
    mulsd %xmm4, %xmm2
    movq %rbx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %r8, %r11
    addq %rax, %r11
    movsd %xmm2, (%r11)

    incq %rcx
    jmp .Lj_loop1
.Lend_j_loop1:

    incq %rbx
    jmp .Li_loop1
.Lend_loop1:

    /* ------------------------------------------------------------
       Part 2:  D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
       ------------------------------------------------------------ */
    movq -48(%rbp), %rsi  /* C */
    movq -56(%rbp), %rdx  /* D */

    xorl %ebx, %ebx       /* i = 0 */
.Li_loop2:
    cmpq %r12, %rbx
    jge .Lend_loop2

    xorl %ecx, %ecx       /* j = 0 */
.Lj_loop2:
    cmpq %r15, %rcx       /* j < nl */
    jge .Lend_j_loop2

    xorpd %xmm2, %xmm2    /* sum = 0 */

    xorl %r10d, %r10d     /* k = 0 */
.Lk_loop2:
    cmpq %r13, %r10       /* k < nj */
    jge .Lend_k_loop2

    /* Load tmp[i][k] */
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax
    movq %r8, %r11
    addq %rax, %r11
    movsd (%r11), %xmm0

    /* Load C[k][j] */
    movq %r10, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rsi, %r11
    addq %rax, %r11
    movsd (%r11), %xmm1

    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2

    incq %r10
    jmp .Lk_loop2
.Lend_k_loop2:

    /* D[i][j] = beta * D[i][j] + sum */
    movq %rbx, %rax
    imulq %r15, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movq %rdx, %r11
    addq %rax, %r11
    movsd (%r11), %xmm0

    mulsd %xmm5, %xmm0
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r11)

    incq %rcx
    jmp .Lj_loop2
.Lend_j_loop2:

    incq %rbx
    jmp .Li_loop2
.Lend_loop2:

    /* Epilogue */
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
