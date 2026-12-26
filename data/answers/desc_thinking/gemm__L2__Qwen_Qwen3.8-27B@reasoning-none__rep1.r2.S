    .section .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# System V x86-64:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8 = A
#   %r9 = B

    .cfi_startproc

    # Save callee-saved GPRs: rbx, rbp, r12-r15
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    .cfi_adjust_cfa_offset 48
    .cfi_rel_offset %rbx, 0
    .cfi_rel_offset %rbp, 8
    .cfi_rel_offset %r12, 16
    .cfi_rel_offset %r13, 24
    .cfi_rel_offset %r14, 32
    .cfi_rel_offset %r15, 40

    # Save alpha and beta onto the stack
    movsd %xmm0, 48(%rsp)   # save alpha
    movsd %xmm1, 56(%rsp)   # save beta

    # %rdi = ni, %rsi = nj, %rdx = nk
    # %rcx = C, %r8 = A, %r9 = B

    # Precompute nj*8 for B stride
    movq %rsi, %rax
    shlq $3, %rax            # rax = nj*8 (bytes)
    movq %rax, %rbx          # %rbx = nj*8

    # i = 0
    xorq %r14, %r14

    .Lgemm_i_loop:
    cmpq %rdi, %r14
    jge .Lgemm_done

    # j = 0
    xorq %r15, %r15

    .Lgemm_j_loop:
    cmpq %rsi, %r15
    jge .Lgemm_next_i

    # Compute C[i][j]
    # A[i][k] = A[i*nk + k]
    # B[k][j] = B[k*nj + j]
    # C[i][j] = C[i*nj + j]

    # A_row_base = A + i*nk
    movq %rdx, %rax
    imulq %r14, %rax
    addq %r8, %rax
    movq %rax, %r11          # %r11 = A + i*nk

    # B_col_base = B + j
    movq %r15, %rax
    addq %r9, %rax
    movq %rax, %r12          # %r12 = B + j

    # C_elem = C + i*nj + j
    movq %rsi, %rax
    imulq %r14, %rax
    addq %r15, %rax
    addq %rcx, %rax
    movq %rax, %r13          # %r13 = C + i*nj + j

    # Initialize sum = 0
    xorpd %xmm4, %xmm4

    # k = 0
    xorq %rbp, %rbp

    .Lgemm_k_loop:
    cmpq %rdx, %rbp
    jge .Lgemm_end_k

    # Load A[i][k] = A_row_base + k*8
    movsd (%r11,%rbp,8), %xmm5

    # Load B[k][j] = B + j + k*(nj*8) = r12 + k*rbx
    movq %rbp, %r10
    imulq %rbx, %r10         # r10 = k * nj*8
    addq %r12, %r10          # r10 = B + j + k*nj*8
    movsd (%r10), %xmm6      # B[k][j]

    # product = A[i][k] * B[k][j]
    mulsd %xmm6, %xmm5

    # sum += product
    addsd %xmm5, %xmm4

    incq %rbp
    jmp .Lgemm_k_loop

    .Lgemm_end_k:
    # sum is in %xmm4
    # result = alpha * sum + beta * C[i][j]

    # Load C[i][j]
    movsd (%r13), %xmm5

    # Load alpha and beta from stack
    movsd 48(%rsp), %xmm0    # alpha
    movsd 56(%rsp), %xmm1    # beta

    # tmp1 = alpha * sum
    mulsd %xmm4, %xmm0

    # tmp2 = beta * C[i][j]
    mulsd %xmm5, %xmm1

    # result = tmp1 + tmp2
    addsd %xmm1, %xmm0

    # Store to C[i][j]
    movsd %xmm0, (%r13)

    .Lgemm_next_i:
    incq %r15
    jmp .Lgemm_j_loop

    .Lgemm_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .cfi_endproc

    .section .note.GNU-stack,"",@progbits
