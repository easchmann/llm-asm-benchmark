/* mm2: D = alpha * A * B * C + beta * D */
/* System V AMD64 calling convention, AT&T syntax */

.text
.globl mm2
.type mm2, @function

mm2:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save integer arguments in callee-saved registers */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */

    /* Load pointer arguments from stack */
    movq 16(%rbp), %rbx      /* B */
    movq 24(%rbp), %r10      /* C */
    movq 32(%rbp), %r11      /* D */
    /* r8 = tmp, r9 = A */
    /* xmm0 = alpha, xmm1 = beta */

    /* ---------- First pass: tmp = alpha * A * B ---------- */
    xorl %ecx, %ecx          /* i = 0 */
.L_i1:
    cmpq %r12, %rcx
    jge .L_i1_end

    xorl %edx, %edx          /* j = 0 */
.L_j1:
    cmpq %r13, %rdx
    jge .L_j1_end

    vxorpd %xmm2, %xmm2, %xmm2   /* sum = 0 */

    xorl %esi, %esi          /* k = 0 */
.L_k1:
    cmpq %r14, %rsi
    jge .L_k1_end

    /* load A[i][k] */
    movq %rcx, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    leaq (%r9,%rax,8), %rdi
    vmovsd (%rdi), %xmm3

    /* load B[k][j] */
    movq %rsi, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    leaq (%rbx,%rax,8), %rdi
    vmovsd (%rdi), %xmm4

    /* sum += A[i][k] * B[k][j] */
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    incq %rsi
    jmp .L_k1
.L_k1_end:

    /* tmp[i][j] = alpha * sum */
    vmulsd %xmm0, %xmm2, %xmm3
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    leaq (%r8,%rax,8), %rdi
    vmovsd %xmm3, (%rdi)

    incq %rdx
    jmp .L_j1
.L_j1_end:

    incq %rcx
    jmp .L_i1
.L_i1_end:

    /* ---------- Second pass: D = tmp * C + beta * D ---------- */
    xorl %ecx, %ecx          /* i = 0 */
.L_i2:
    cmpq %r12, %rcx
    jge .L_i2_end

    xorl %edx, %edx          /* l = 0 */
.L_l2:
    cmpq %r15, %rdx
    jge .L_l2_end

    vxorpd %xmm2, %xmm2, %xmm2   /* sum = 0 */

    xorl %esi, %esi          /* j = 0 */
.L_j2:
    cmpq %r13, %rsi
    jge .L_j2_end

    /* load tmp[i][j] */
    movq %rcx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    leaq (%r8,%rax,8), %rdi
    vmovsd (%rdi), %xmm3

    /* load C[j][l] */
    movq %rsi, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    leaq (%r10,%rax,8), %rdi
    vmovsd (%rdi), %xmm4

    /* sum += tmp[i][j] * C[j][l] */
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    incq %rsi
    jmp .L_j2
.L_j2_end:

    /* D[i][l] = beta * D[i][l] + sum */
    movq %rcx, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    leaq (%r11,%rax,8), %rdi
    vmovsd (%rdi), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3  /* beta * D[i][l] */
    vaddsd %xmm2, %xmm3, %xmm3  /* + sum */
    vmovsd %xmm3, (%rdi)

    incq %rdx
    jmp .L_l2
.L_l2_end:

    incq %rcx
    jmp .L_i2
.L_i2_end:

    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
