    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to stable registers */
    movq  %rdi, %r13          /* ni */
    movq  %rsi, %r14          /* nj */
    movq  %rdx, %r15          /* nk */
    movq  %rcx, %rbx          /* nl */
    movsd %xmm0, %xmm8        /* alpha */
    movsd %xmm1, %xmm9        /* beta */

    /* Load matrix pointers from stack */
    movq  56(%rsp), %r10      /* B */
    movq  64(%rsp), %r11      /* C */
    movq  72(%rsp), %r12      /* D */

    /* tmp = alpha * A * B */
    xorq  %rbp, %rbp          /* i = 0 */
.L_i_loop:
    cmpq  %r13, %rbp
    jge   .L_i_done

    /* rsi = A + i*nk */
    movq  %rbp, %rax
    imulq %r15, %rax
    leaq  (%r9,%rax,8), %rsi

    /* rdi = tmp + i*nj */
    movq  %rbp, %rax
    imulq %r14, %rax
    leaq  (%r8,%rax,8), %rdi

    xorq  %rcx, %rcx          /* j = 0 */
.L_j_loop:
    cmpq  %r14, %rcx
    jge   .L_j_done

    /* sum = 0.0 */
    vxorpd %xmm0, %xmm0, %xmm0

    xorq  %rdx, %rdx          /* k = 0 */
.L_k_loop:
    cmpq  %r15, %rdx
    jge   .L_k_done

    /* load A[i*nk + k] */
    vmovsd (%rsi,%rdx,8), %xmm1

    /* load B[k*nj + j] */
    movq  %rdx, %rax
    imulq %r14, %rax
    addq  %rcx, %rax
    vmovsd (%r10,%rax,8), %xmm2

    /* sum += A[i,nk+k] * B[k,nj+j] */
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq  %rdx
    jmp   .L_k_loop
.L_k_done:

    /* tmp[i*nj+j] = sum * alpha */
    vmulsd %xmm8, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)

    incq  %rcx
    jmp   .L_j_loop
.L_j_done:

    incq  %rbp
    jmp   .L_i_loop
.L_i_done:

    /* D = beta * D + tmp * C */
    xorq  %rbp, %rbp          /* i = 0 */
.L_i2_loop:
    cmpq  %r13, %rbp
    jge   .L_i2_done

    /* rsi = D + i*nl */
    movq  %rbp, %rax
    imulq %rbx, %rax
    leaq  (%r12,%rax,8), %rsi

    /* rdi = tmp + i*nj */
    movq  %rbp, %rax
    imulq %r14, %rax
    leaq  (%r8,%rax,8), %rdi

    xorq  %rcx, %rcx          /* l = 0 */
.L_l_loop:
    cmpq  %rbx, %rcx
    jge   .L_l_done

    /* sum = 0.0 */
    vxorpd %xmm0, %xmm0, %xmm0

    xorq  %rdx, %rdx          /* j = 0 */
.L_j2_loop:
    cmpq  %r14, %rdx
    jge   .L_j2_done

    /* load tmp[i*nj + j] */
    vmovsd (%rdi,%rdx,8), %xmm1

    /* load C[j*nl + l] */
    movq  %rdx, %rax
    imulq %rbx, %rax
    addq  %rcx, %rax
    vmovsd (%r11,%rax,8), %xmm2

    /* sum += tmp[i*nj+j] * C[j*nl+l] */
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq  %rdx
    jmp   .L_j2_loop
.L_j2_done:

    /* load D[i*nl+l] */
    vmovsd (%rsi,%rcx,8), %xmm1
    /* beta * D[i*nl+l] */
    vmulsd %xmm9, %xmm1, %xmm1
    /* + sum */
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%rsi,%rcx,8)

    incq  %rcx
    jmp   .L_l_loop
.L_l_done:

    incq  %rbp
    jmp   .L_i2_loop
.L_i2_done:

    /* Restore callee-saved registers */
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
