.text
.globl gemm
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move and preserve arguments
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %rbx          # nk
    movsd %xmm0, %xmm2       # alpha
    movsd %xmm1, %xmm3       # beta
    vbroadcastsd %xmm3, %ymm3 # broadcast beta to all 4 lanes for vector path

    # rcx = C, r8 = A, r9 = B (already)

    xorl %r12d, %r12d        # i = 0
.L_i_loop:
    cmpq %r10, %r12
    jge .L_done_i

    # A_row = A + i * nk
    movq %r12, %rax
    imulq %rbx, %rax
    leaq (%r8, %rax, 8), %r13

    # C_row = C + i * nj
    movq %r12, %rax
    imulq %r11, %rax
    leaq (%rcx, %rax, 8), %r14

    # j = 0
    xorl %r15d, %r15d

    # Vector loop limit = nj - 4
    movq %r11, %rsi
    subq $4, %rsi
    cmpq %rsi, %r15
    jg .L_vec_done

.L_vec_loop:
    # Load 4 doubles of C and multiply by beta
    vmovupd (%r14, %r15, 8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0

    # k loop for vector block
    xorl %edx, %edx          # k = 0
.L_k_vec:
    # scalar = alpha * A[i,k]
    vmovsd (%r13, %rdx, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4    # broadcast scalar

    # Load B[k*nj + j .. j+3]
    movq %rdx, %rax
    imulq %r11, %rax
    addq %r15, %rax
    vmovupd (%r9, %rax, 8), %ymm5

    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm0, %ymm0

    incq %rdx
    cmpq %rbx, %rdx
    jl .L_k_vec

    # Store accumulator to C
    vmovupd %ymm0, (%r14, %r15, 8)

    addq $4, %r15
    cmpq %rsi, %r15
    jle .L_vec_loop

.L_vec_done:
    # Scalar tail (remaining j)
    cmpq %r11, %r15
    jge .L_next_i

.L_scalar_loop:
    # acc = beta * C[i,j]
    vmovsd (%r14, %r15, 8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0

    # k loop for scalar
    xorl %edx, %edx          # k = 0
.L_k_scalar:
    vmovsd (%r13, %rdx, 8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1       # alpha * A[i,k]
    movq %rdx, %rax
    imulq %r11, %rax
    addq %r15, %rax
    vmovsd (%r9, %rax, 8), %xmm4     # B[k*nj+j]
    vmulsd %xmm1, %xmm4, %xmm4       # alpha*A[i,k]*B[k,j]
    vaddsd %xmm4, %xmm0, %xmm0

    incq %rdx
    cmpq %rbx, %rdx
    jl .L_k_scalar

    vmovsd %xmm0, (%r14, %r15, 8)
    incq %r15
    cmpq %r11, %r15
    jl .L_scalar_loop

.L_next_i:
    incq %r12
    jmp .L_i_loop

.L_done_i:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
