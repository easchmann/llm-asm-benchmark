    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
C0p25:  .double 0.25
C0p125: .double 0.125

heat3d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp            # space for xmm8, xmm9
    movupd %xmm8, 0(%rsp)
    movupd %xmm9, 16(%rsp)

    # Move arguments to preserved registers
    movq %rdi, %r14           # tsteps
    movq %rsi, %r12           # n
    movq %rdx, %r13           # A
    movq %rcx, %r15           # B

    # Compute n_sq = n * n
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %rbx           # n_sq

    # n-2
    movq %r12, %rbp
    subq $2, %rbp             # rbp = n-2

    # Strides in bytes
    movq %rbx, %rax
    shlq $3, %rax
    movq %rax, %rdx           # stride_i_bytes = n_sq * 8
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %rsi           # stride_j_bytes = n * 8

    # Load constants
    movsd C0p25(%rip), %xmm8
    movsd C0p125(%rip), %xmm9

    testq %r14, %r14
    jz .done

.outer_loop:
    # ============ Phase 1: B from A ============
    # i loop
    movq $1, %r8              # i = 1
    cmpq %rbp, %r8
    jg .phase1_done
.phase1_i_loop:
    # base_i = i * n_sq
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %r11           # r11 = base_i

    # j loop
    movq $1, %r9              # j = 1
    cmpq %rbp, %r9
    jg .phase1_i_next
.phase1_j_loop:
    # base_ij = base_i + j*n
    movq %r9, %rax
    imulq %r12, %rax
    addq %r11, %rax           # rax = base_ij (element offset)

    # pointer to A[base_ij + 1]
    leaq (%r13,%rax,8), %r10
    addq $8, %r10             # r10 = &A[base_ij+1]

    # k loop
    movq $1, %rcx             # k = 1
    cmpq %rbp, %rcx
    jg .phase1_j_next
.phase1_k_loop:
    # Load A neighbors
    movsd (%r10), %xmm0       # A_center
    movsd -8(%r10), %xmm1     # A_mk
    movsd 8(%r10), %xmm2      # A_pk

    # A_mi = center - stride_i
    movq %r10, %rax
    subq %rdx, %rax
    movsd (%rax), %xmm3

    # A_pi = center + stride_i
    movq %r10, %rax
    addq %rdx, %rax
    movsd (%rax), %xmm4

    # A_mj = center - stride_j
    movq %r10, %rax
    subq %rsi, %rax
    movsd (%rax), %xmm5

    # A_pj = center + stride_j
    movq %r10, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm6

    # sum = mk + mi + pi + mj + pj + pk
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    addsd %xmm2, %xmm1        # xmm1 = sum

    # B = 0.25 * center + 0.125 * sum
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm1
    addsd %xmm0, %xmm1        # xmm1 = B value

    # Store to B[base_ij + k]
    movq %r10, %rax
    subq %r13, %rax           # offset from A start
    addq %r15, %rax           # pointer in B
    movsd %xmm1, (%rax)

    # Increment k
    incq %rcx
    addq $8, %r10             # advance pointer by 8 bytes
    cmpq %rbp, %rcx
    jle .phase1_k_loop

.phase1_j_next:
    incq %r9
    cmpq %rbp, %r9
    jle .phase1_j_loop

.phase1_i_next:
    incq %r8
    cmpq %rbp, %r8
    jle .phase1_i_loop
.phase1_done:

    # ============ Phase 2: A from B ============
    # i loop
    movq $1, %r8              # i = 1
    cmpq %rbp, %r8
    jg .phase2_done
.phase2_i_loop:
    # base_i = i * n_sq
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %r11           # r11 = base_i

    # j loop
    movq $1, %r9              # j = 1
    cmpq %rbp, %r9
    jg .phase2_i_next
.phase2_j_loop:
    # base_ij = base_i + j*n
    movq %r9, %rax
    imulq %r12, %rax
    addq %r11, %rax           # rax = base_ij

    # pointer to B[base_ij + 1]
    leaq (%r15,%rax,8), %r10
    addq $8, %r10

    # k loop
    movq $1, %rcx             # k = 1
    cmpq %rbp, %rcx
    jg .phase2_j_next
.phase2_k_loop:
    # Load B neighbors
    movsd (%r10), %xmm0       # B_center
    movsd -8(%r10), %xmm1     # B_mk
    movsd 8(%r10), %xmm2      # B_pk

    # B_mi = center - stride_i
    movq %r10, %rax
    subq %rdx, %rax
    movsd (%rax), %xmm3

    # B_pi = center + stride_i
    movq %r10, %rax
    addq %rdx, %rax
    movsd (%rax), %xmm4

    # B_mj = center - stride_j
    movq %r10, %rax
    subq %rsi, %rax
    movsd (%rax), %xmm5

    # B_pj = center + stride_j
    movq %r10, %rax
    addq %rsi, %rax
    movsd (%rax), %xmm6

    # sum = mk + mi + pi + mj + pj + pk
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1
    addsd %xmm2, %xmm1        # xmm1 = sum

    # A = 0.25 * center + 0.125 * sum
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm1
    addsd %xmm0, %xmm1        # xmm1 = A value

    # Store to A[base_ij + k]
    movq %r10, %rax
    subq %r15, %rax           # offset from B start
    addq %r13, %rax           # pointer in A
    movsd %xmm1, (%rax)

    # Increment k
    incq %rcx
    addq $8, %r10
    cmpq %rbp, %rcx
    jle .phase2_k_loop

.phase2_j_next:
    incq %r9
    cmpq %rbp, %r9
    jle .phase2_j_loop

.phase2_i_next:
    incq %r8
    cmpq %rbp, %r8
    jle .phase2_i_loop
.phase2_done:

    # Decrement tsteps counter
    decq %r14
    jnz .outer_loop

.done:
    # Restore callee-saved registers
    movupd 0(%rsp), %xmm8
    movupd 16(%rsp), %xmm9
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
