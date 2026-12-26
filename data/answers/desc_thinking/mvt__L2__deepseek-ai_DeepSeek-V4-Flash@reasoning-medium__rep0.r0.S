/* mvt: x1 = x1 + A*y_1, x2 = x2 + A^T*y_2 */
    .text
    .globl mvt
    .type mvt, @function

mvt:
    /* Save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to callee-saved registers */
    mov %rdi, %r12          /* n */
    mov %rsi, %r13          /* x1 */
    mov %rdx, %r14          /* x2 */
    mov %rcx, %r15          /* y_1 */
    mov %r8,  %rbx          /* y_2 */
    mov %r9,  %rbp          /* A */

    /* ---- Compute x1 = x1 + A * y_1 ---- */
    xor %r9, %r9            /* i = 0 */
.L1_outer:
    cmp %r12, %r9
    jge .L1_done

    /* r10 = A + i*n (double pointer) */
    mov %r9, %rax
    imul %r12, %rax
    lea (%rbp,%rax,8), %r10

    /* Vector accumulator (zero) */
    vxorpd %ymm0, %ymm0, %ymm0
    xor %r11, %r11          /* j = 0 */

.L1_inner_vec:
    lea 4(%r11), %rax
    cmp %r12, %rax
    jg .L1_reduce

    vmovupd (%r10,%r11,8), %ymm1   /* A[i*n + j..j+3] */
    vmovupd (%r15,%r11,8), %ymm2   /* y_1[j..j+3] */
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $4, %r11
    jmp .L1_inner_vec

.L1_reduce:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   /* total sum in low 64 bits */

.L1_tail:
    /* Scalar tail */
    cmp %r11, %r12
    jle .L1_add
.L1_tail_loop:
    movsd (%r10,%r11,8), %xmm1   /* A[i*n + j] */
    movsd (%r15,%r11,8), %xmm2   /* y_1[j] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r11
    cmp %r11, %r12
    jg .L1_tail_loop

.L1_add:
    /* x1[i] += sum */
    movsd (%r13,%r9,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13,%r9,8)

    inc %r9
    jmp .L1_outer
.L1_done:

    /* ---- Compute x2 = x2 + A^T * y_2 ---- */
    xor %r9, %r9            /* j = 0 */
.L2_outer:
    cmp %r12, %r9
    jge .L2_done

    /* r10 = A + j*n (double pointer) */
    mov %r9, %rax
    imul %r12, %rax
    lea (%rbp,%rax,8), %r10

    /* broadcast y_2[j] */
    movsd (%rbx,%r9,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xor %r11, %r11          /* i = 0 */
.L2_inner_vec:
    lea 4(%r11), %rax
    cmp %r12, %rax
    jg .L2_tail

    vmovupd (%r14,%r11,8), %ymm1   /* x2[i..i+3] */
    vmovupd (%r10,%r11,8), %ymm2   /* A[j*n + i..i+3] */
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r11,8)
    add $4, %r11
    jmp .L2_inner_vec

.L2_tail:
    cmp %r11, %r12
    jle .L2_next_j
.L2_tail_loop:
    movsd (%r10,%r11,8), %xmm1   /* A[j*n + i] */
    mulsd %xmm0, %xmm1           /* * y_2[j] */
    movsd (%r14,%r11,8), %xmm2   /* x2[i] */
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r14,%r11,8)
    inc %r11
    cmp %r11, %r12
    jg .L2_tail_loop

.L2_next_j:
    inc %r9
    jmp .L2_outer
.L2_done:

    /* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mvt, .-mvt
