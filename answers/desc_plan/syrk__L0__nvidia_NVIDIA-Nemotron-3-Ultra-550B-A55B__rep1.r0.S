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
    vmovsd %xmm1, %xmm6
    vbroadcastsd %xmm6, %ymm6

    /* Keep alpha in xmm7 for scalar multiply */
    vmovsd %xmm0, %xmm7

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
    /* Vectorized part: j from 0 to i step 4 */
    xorq %rbp, %rbp        /* j = 0 */
    leaq 1(%rbx), %r10     /* r10 = i+1 (limit) */
.L_scale_vec:
    cmpq %r10, %rbp
    jge .L_scale_scalar    /* if j >= i+1, go to scalar */
    /* load 4 doubles from C_row_i + j*8 */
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

    /* Dot product over k: accumulator in ymm3 */
    vxorpd %ymm3, %ymm3, %ymm3
    xorq %r8, %r8          /* k = 0 */

    /* Vectorized k loop: step 4 while k <= m-4 */
    movq %r13, %rax
    andq $-4, %rax         /* m_vec_limit = m & ~3 */
    testq %rax, %rax
    je .L_dot_scalar       /* if m < 4, skip vector loop */
.L_dot_vec:
    cmpq %rax, %r8
    jge .L_dot_scalar
    vmovupd (%r9,%r8,8), %ymm0       /* A[i, k:k+3] */
    vmovupd (%r11,%r8,8), %ymm1      /* A[j, k:k+3] */
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm3, %ymm3
    addq $4, %r8
    jmp .L_dot_vec

    /* Scalar remainder for k */
.L_dot_scalar:
    cmpq %r13, %r8
    jge .L_dot_done
.L_dot_scalar_loop:
    vmovsd (%r9,%r8,8), %xmm0
    vmovsd (%r11,%r8,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm3, %xmm3       /* add to low element of ymm3 */
    incq %r8
    cmpq %r13, %r8
    jl .L_dot_scalar_loop
.L_dot_done:

    /* Horizontal sum of ymm3 -> xmm4 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3      /* sum in low 64 bits of xmm3 */
    vmovsd %xmm3, %xmm4              /* xmm4 = dot */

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
