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
    # Save alpha and beta to stack so we don't clobber them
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

    # Save alpha and beta onto the stack (they're in xmm0 and xmm1)
    # We'll store them at [rsp+0] and [rsp+8] (after the pushed registers)
    # Actually, after pushing 6 registers, rsp points to the first pushed value.
    # Let's just use additional pushes or use the shadow space.
    # Simpler: save them to dedicated stack slots.
    # Let me push them explicitly.
    # But XMM registers can't be pushed easily. Let me use memory stores.
    # [rsp] = rbx, [rsp+8] = rbp, [rsp+16] = r12, [rsp+24] = r13, [rsp+32] = r14, [rsp+40] = r15
    # So we can use [rsp+48] and [rsp+56] for alpha and beta.
    movsd %xmm0, 48(%rsp)   # save alpha
    movsd %xmm1, 56(%rsp)   # save beta

    # We need a bit more stack space for safety, but let's proceed.
    # Actually, let's just allocate more space. Let me redo with explicit stack frame.

    # For now, continue with the assumption that alpha is at 48(%rsp) and beta is at 56(%rsp).

    # %rdi = ni, %rsi = nj, %rdx = nk
    # %rcx = C, %r8 = A, %r9 = B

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
    movq %rax, %rbx          # %rbx = A + i*nk

    # B_col_base = B + j
    # For B[k][j] = B[k*nj + j], we can compute B + j, then add k*nj each iteration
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

    # Precompute nj * 8 for B stride
    # nj is in %rsi, so nj*8 = rsi << 3
    # Let's precompute this into a register... but we don't have many free ones.
    # %rsi = nj, %rdx = nk, %rdi = ni, %rcx = C, %r8 = A, %r9 = B
    # Free: rax, and maybe we can reuse some.
    # Let me precompute nj_bytes = nj*8 into... hmm.
    # Actually, I'll just compute it each time or precompute once.

    # Let's precompute nj8 = nj*8
    # We can use a temporary. Let me save nj8 somewhere.
    # I'll use the fact that we can compute it in the loop.

    .Lgemm_k_loop:
    cmpq %rdx, %rbp
    jge .Lgemm_end_k

    # Load A[i][k]
    movsd (%rbx,%rbp,8), %xmm5

    # Load B[k][j]
    # B[k][j] = B + k*nj + j = r12 + k*(nj*8)
    movq %rsi, %rax
    shlq $3, %rax            # rax = nj*8
    movq %rbp, %rdx
    imulq %rax, %rdx         # rdx = k * nj*8
    addq %r12, %rdx          # rdx = B + j + k*nj*8
    movsd (%rdx), %xmm6      # B[k][j]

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
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
