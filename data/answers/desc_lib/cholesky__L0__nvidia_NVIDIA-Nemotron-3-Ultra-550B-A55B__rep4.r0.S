.section .text
.global cholesky
.type cholesky, @function
.align 16

cholesky:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi = n, rsi = A */
    movq    %rdi, %rbx        /* rbx = n (preserved) */
    movq    %rsi, %r12        /* r12 = A (base pointer) */
    xorq    %r13, %r13        /* r13 = j = 0 */

    /* Zero constant in xmm7 for comparisons */
    vxorpd  %xmm7, %xmm7, %xmm7

.L_j_loop:
    cmpq    %rbx, %r13
    jge     .L_success        /* if j >= n, done */

    /* Compute j * n */
    movq    %r13, %rax
    mulq    %rbx              /* rax = j * n */
    movq    %rax, %r15        /* r15 = j * n */

    /* Load d = A[j][j] */
    vmovsd  (%r12, %r15, 8), %xmm0
    vmovsd  (%r12, %r15, 8), %xmm0  /* actually we need index j*n + j, so add j */
    leaq    (%r15, %r13), %rax
    vmovsd  (%r12, %rax, 8), %xmm0  /* d = A[j*n + j] */

    /* Vector accumulator for sum of squares */
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Vectorized k-loop for squares (k = 0 .. j-1, step 4) */
    movq    %r13, %rcx
    shrq    $2, %rcx          /* rcx = j / 4 */
    testq   %rcx, %rcx
    jz      .L_scalar_k1

    xorq    %rdx, %rdx        /* k = 0 */
.L_vector_k1:
    vmovupd (%r12, %r15, 8), %ymm2
    vaddpd  %ymm2, %ymm2, %ymm2  /* dummy to avoid unused? Wait, we need to load A[j][k] */
    /* Correct load: base = r12 + r15*8, index = rdx*8 */
    vmovupd (%r12, %r15, 8), %ymm2  /* This is wrong. We need offset (r15+rdx)*8 */
    /* We'll use a base register for row j */
    leaq    (%r12, %r15, 8), %r8    /* r8 = &A[j][0] */
    vmovupd (%r8, %rdx, 8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rdx
    decq    %rcx
    jnz     .L_vector_k1

.L_scalar_k1:
    /* rdx = next k (multiple of 4) */
    cmpq    %r13, %rdx
    jge     .L_after_k1
    /* scalar loop for remainder */
    leaq    (%r12, %r15, 8), %r8    /* r8 = &A[j][0] */
.L_scalar_k1_body:
    vmovsd  (%r8, %rdx, 8), %xmm2
    mulsd   %xmm2, %xmm2
    vsubsd  %xmm2, %xmm0, %xmm0     /* d -= square */
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L_scalar_k1_body

.L_after_k1:
    /* Horizontal sum of ymm1 and subtract from d */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     /* d -= sum_vector */

    /* Check if d > 0 */
    vucomisd %xmm7, %xmm0           /* compare 0 with d */
    jbe     .L_not_positive         /* if d <= 0, return j+1 */

    /* d = sqrt(d) */
    vsqrtsd %xmm0, %xmm0, %xmm0

    /* Store d back to A[j][j] */
    vmovsd  %xmm0, (%r12, %rax, 8)  /* rax = j*n + j */

    /* Prepare for i-loop: i from j+1 to n-1 */
    movq    %r13, %r14
    incq    %r14                    /* i = j+1 */
    cmpq    %rbx, %r14
    jge     .L_next_j               /* if j+1 >= n, skip */

    /* Row j base address */
    leaq    (%r12, %r15, 8), %r15   /* r15 = &A[j][0] */

.L_i_loop:
    /* Compute i * n */
    movq    %r14, %rax
    mulq    %rbx                    /* rax = i * n */
    /* Address of A[i][j] = A + (i*n + j)*8 */
    leaq    (%rax, %r13), %rdx
    vmovsd  (%r12, %rdx, 8), %xmm3  /* s = A[i][j] */

    /* Row i base address */
    leaq    (%r12, %rax, 8), %r8    /* r8 = &A[i][0] */

    /* Dot product of row i[0..j-1] and row j[0..j-1] */
    vxorpd  %ymm4, %ymm4, %ymm4     /* accumulator */
    xorq    %rcx, %rcx              /* k = 0 */
    movq    %r13, %r9
    shrq    $2, %r9                 /* r9 = j / 4 */
    testq   %r9, %r9
    jz      .L_scalar_k2

.L_vector_k2:
    vmovupd (%r8, %rcx, 8), %ymm5
    vmovupd (%r15, %rcx, 8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rcx
    decq    %r9
    jnz     .L_vector_k2

.L_scalar_k2:
    cmpq    %r13, %rcx
    jge     .L_after_k2
.L_scalar_k2_body:
    vmovsd  (%r8, %rcx, 8), %xmm5
    vmovsd  (%r15, %rcx, 8), %xmm6
    mulsd   %xmm6, %xmm5
    vsubsd  %xmm5, %xmm3, %xmm3     /* s -= product */
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L_scalar_k2_body

.L_after_k2:
    /* Horizontal sum of ymm4 and subtract from s */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm3, %xmm3     /* s -= dot */

    /* s = s / d */
    vdivsd  %xmm0, %xmm3, %xmm3

    /* Store s to A[i][j] */
    vmovsd  %xmm3, (%r12, %rdx, 8)

    /* Next i */
    incq    %r14
    cmpq    %rbx, %r14
    jl      .L_i_loop

.L_next_j:
    incq    %r13
    jmp     .L_j_loop

.L_not_positive:
    movq    %r13, %rax
    incq    %rax
    jmp     .L_return

.L_success:
    xorq    %rax, %rax

.L_return:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
