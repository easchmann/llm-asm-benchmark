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
    movq %rdi, %rbx          /* n */
    movq %rsi, %r12          /* x1 */
    movq %rdx, %r13          /* x2 */
    movq %rcx, %r14          /* y_1 */
    movq %r8, %r15           /* y_2 */
    movq %r9, %rbp           /* A */

    /* x1 = x1 + A * y_1 */
    xor %r10, %r10           /* i = 0 */
.L_x1_i_loop:
    cmp %rbx, %r10
    jge .L_x1_done

    /* r11 = &A[i*n] */
    mov %r10, %rax
    imul %rbx, %rax
    shl $3, %rax
    lea (%rbp, %rax), %r11

    /* sum = 0 */
    vxorpd %ymm0, %ymm0, %ymm0

    /* inner loop */
    xor %r8, %r8             /* j = 0 */
    cmp $4, %rbx
    jl .L_x1_scalar_tail

    /* set limit r9 = n - 4 */
    mov %rbx, %r9
    sub $4, %r9
.L_x1_vec_loop:
    vmovupd (%r11, %r8, 8), %ymm1
    vmovupd (%r14, %r8, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    add $4, %r8
    cmp %r9, %r8
    jle .L_x1_vec_loop

    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   /* now xmm0[0] contains total sum */

.L_x1_scalar_tail:
    /* process remaining j from r8 to n-1 (scalar) */
    cmp %rbx, %r8
    jge .L_x1_add_sum
.L_x1_scalar_tail_loop:
    mov %r8, %rax
    shl $3, %rax
    vmovsd (%r11, %rax), %xmm1   /* A[i*n+j] */
    vmovsd (%r14, %rax), %xmm2   /* y1[j] */
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    inc %r8
    cmp %rbx, %r8
    jl .L_x1_scalar_tail_loop

.L_x1_add_sum:
    /* x1[i] += sum */
    mov %r10, %rax
    shl $3, %rax               /* i*8 */
    vmovsd (%r12, %rax), %xmm1  /* load x1[i] */
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12, %rax)  /* store back */

    inc %r10
    jmp .L_x1_i_loop
.L_x1_done:

    /* x2 = x2 + A^T * y_2, i.e., for each row j: x2 += y2[j] * A[j*n + :] */
    xor %r10, %r10             /* j = 0 */
.L_x2_j_loop:
    cmp %rbx, %r10
    jge .L_x2_done

    /* broadcast y2[j] */
    mov %r10, %rax
    shl $3, %rax
    vbroadcastsd (%r15, %rax), %ymm4

    /* r11 = &A[j*n] */
    mov %r10, %rax
    imul %rbx, %rax
    shl $3, %rax
    lea (%rbp, %rax), %r11

    /* inner loop over i */
    xor %r8, %r8               /* i = 0 */
    cmp $4, %rbx
    jl .L_x2_scalar_tail

    /* limit r9 = n - 4 */
    mov %rbx, %r9
    sub $4, %r9
.L_x2_vec_loop:
    vmovupd (%r11, %r8, 8), %ymm1   /* A[j*n+i] */
    vmulpd %ymm1, %ymm4, %ymm2       /* scaled */
    vmovupd (%r13, %r8, 8), %ymm3    /* x2[i] */
    vaddpd %ymm2, %ymm3, %ymm2
    vmovupd %ymm2, (%r13, %r8, 8)    /* store */
    add $4, %r8
    cmp %r9, %r8
    jle .L_x2_vec_loop

.L_x2_scalar_tail:
    cmp %rbx, %r8
    jge .L_x2_j_next
.L_x2_scalar_tail_loop:
    mov %r8, %rax
    shl $3, %rax
    vmovsd (%r11, %rax), %xmm1   /* A[j*n+i] */
    vmulsd %xmm1, %xmm4, %xmm2   /* * y2[j] */
    vmovsd (%r13, %rax), %xmm3   /* x2[i] */
    vaddsd %xmm2, %xmm3, %xmm2
    vmovsd %xmm2, (%r13, %rax)
    inc %r8
    cmp %rbx, %r8
    jl .L_x2_scalar_tail_loop

.L_x2_j_next:
    inc %r10
    jmp .L_x2_j_loop
.L_x2_done:

    /* restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size mvt, .-mvt

.section .note.GNU-stack,"",@progbits
