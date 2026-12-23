.section .text
.align 16
.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* m */
    movq %rdx, %r14        /* C */
    movq %rcx, %r15        /* A */

    /* Broadcast beta to ymm6 */
    movsd %xmm1, %xmm6     /* beta -> xmm6 */
    vbroadcastsd %xmm6, %ymm6

    /* Keep alpha in xmm7 for scalar multiply */
    movsd %xmm0, %xmm7     /* alpha -> xmm7 */

    /* Outer loop: i from 0 to n-1 */
    xorq %rbx, %rbx        /* i = 0 */
.L_loop_i:
    cmpq %r12, %rbx
    jge .L_done_i

    /* Compute C_row_i = C + i * n * 8 */
    movq %rbx, %rax
    imulq %r12, %rax       /* i * n */
    leaq (%r14,%rax,8), %r8   /* r8 = C_row_i */

    /* Compute A_row_i = A + i * m * 8 */
    movq %rbx, %rax
    imulq %r13, %rax       /* i * m */
    leaq (%r15,%rax,8), %r9   /* r9 = A_row_i */

    /* Scale C[i, 0..i] by beta */
    /* Vectorized part: j from 0 to i-3 step 4 (only if i >= 3) */
    xorq %rbp, %rbp        /* j = 0 */
    cmpq $3, %rbx
    jl .L_scale_scalar     /* if i < 3, skip vector loop */
    leaq -3(%rbx), %r10
    andq $-4, %r10         /* r10 = max j for vector loop (multiple of 4, <= i-3) */
.L_scale_vec:
    cmpq %r10, %rbp
    jg .L_scale_scalar
    vmovupd (%r8,%rbp,8), %ymm0
    vmulpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rbp,8)
    addq $4, %rbp
    jmp .L_scale_vec

.L_scale_scalar:
    /* Scalar remainder for j from current j to i */
    cmpq %rbx, %rbp
    jg .L_scale_done
.L_scale_scalar_loop:
    vmovsd (%r8,%rbp,8), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rbp,8)
    incq %rbp
    cmpq %rbx, %rbp
    jle .L_scale_scalar_loop
.L_scale_done:

    /* Inner loop: j from 0 to i */
    xorq %rbp, %rbp        /* j = 0 */
.L_loop_j:
    cmpq %rbx, %rbp
    jg .L_done_j

    /* C_ij = C_row_i + j*8 */
    leaq (%r8,%rbp,8), %r10

    /* A_row_j = A + j * m * 8 */
    movq %rbp, %rax
    imulq %r13, %rax       /* j * m */
    leaq (%r15,%rax,8), %r11

    /* Dot product over k */
    /* Vector accumulator in ymm3, scalar accumulator in xmm4 */
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %xmm4, %xmm4, %xmm4
    xorq %rcx, %rcx        /* k = 0 */

    /* Vectorized k loop: step 4 while k < m_vec_limit */
    movq %r13, %rax
    andq $-4, %rax         /* m_vec_limit = m & ~3 */
    testq %rax, %rax
    je .L_dot_scalar       /* if m < 4, skip vector loop */
.L_dot_vec:
    cmpq %rax, %rcx
    jge .L_dot_scalar
    vmovupd (%r9,%rcx,8), %ymm0       /* A[i, k:k+3] */
    vmovupd (%r11,%rcx,8), %ymm1      /* A[j, k:k+3] */
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm3, %ymm3
    addq $4, %rcx
    jmp .L_dot_vec

    /* Horizontal sum of ymm3 -> xmm5, add to scalar accumulator xmm4 */
.L_dot_scalar:
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3      /* sum in low 64 bits of xmm3 */
    vaddsd %xmm3, %xmm4, %xmm4       /* add vector part to scalar accumulator */

    /* Scalar remainder for k */
    cmpq %r13, %rcx
    jge .L_dot_done
.L_dot_scalar_loop:
    vmovsd (%r9,%rcx,8), %xmm0
    vmovsd (%r11,%rcx,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm4, %xmm4       /* add scalar product to accumulator */
    incq %rcx
    cmpq %r13, %rcx
    jl .L_dot_scalar_loop
.L_dot_done:

    /* xmm4 now holds the complete dot product */
    /* Multiply by alpha and add to C[i,j] */
    vmulsd %xmm7, %xmm4, %xmm4       /* alpha * dot */
    vaddsd (%r10), %xmm4, %xmm4
    vmovsd %xmm4, (%r10)

    /* Next j */
    incq %rbp
    jmp .L_loop_j
.L_done_j:

    /* Next i */
    incq %rbx
    jmp .L_loop_i
.L_done_i:

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
