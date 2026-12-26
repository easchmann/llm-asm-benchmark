.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8  = val,     r9  = x,      [rsp+48] = y (after 6 pushes, offset is 48)
    movq 48(%rsp), %rbp       # y -> rbp (callee-saved)
    movq %rdi, %r10           # nrows -> r10 (caller-saved, ok)
    movq %rdx, %r13           # rowptr -> r13
    movq %rcx, %r14           # col -> r14
    movq %r8, %r15            # val -> r15
    movq %r9, %rbx            # x -> rbx

    testq %r10, %r10
    jle .L_end                # if nrows <= 0, exit

    xorl %r12d, %r12d         # i = 0 (row index)

.L_outer_loop:
    cmpq %r10, %r12
    jge .L_end

    # Load rowptr[i] and rowptr[i+1]
    movq (%r13,%r12,8), %rax      # rax = rowptr[i]
    movq 8(%r13,%r12,8), %rdx     # rdx = rowptr[i+1]
    cmpq %rax, %rdx
    je .L_empty_row               # if rowptr[i] == rowptr[i+1], row is empty

    # Initialize vector accumulators (two for ILP)
    vxorpd %ymm0, %ymm0, %ymm0    # sum0 = 0
    vxorpd %ymm1, %ymm1, %ymm1    # sum1 = 0

    movq %rax, %r8                # r8 = current index k
    subq %rax, %rdx               # rdx = number of nonzeros in row (count)
    jmp .L_vector_check

.L_vector_loop:
    # Process 8 elements per iteration using two independent chains (4 each)
    # Chain 0 (even indices): k, k+2, k+4, k+6 -> accumulate into ymm0
    # Chain 1 (odd indices):  k+1, k+3, k+5, k+7 -> accumulate into ymm1

    # --- Chain 0: Load 4 column indices (64-bit) into ymm2 ---
    vmovdqu (%r14,%r8,8), %ymm2

    # Create mask for gather (sign bit = 1 for valid elements)
    # Since we are in the vector loop, count >= 8, all 4 elements are valid.
    vmovdqa .Lmask(%rip), %ymm3
    vgatherqpd %ymm3, (%rbx,%ymm2,8), %ymm4   # ymm4 = x[col[k..k+3*2]]

    # Load 4 matrix values
    vmovupd (%r15,%r8,8), %ymm5

    # Multiply and accumulate into ymm0
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    # --- Chain 1: Load 4 column indices for odd elements (k+8 bytes offset) ---
    vmovdqu 32(%r14,%r8,8), %ymm2

    vgatherqpd %ymm3, (%rbx,%ymm2,8), %ymm4   # ymm4 = x[col[k+1..k+4*2-1]]

    # Load 4 matrix values for odd elements
    vmovupd 32(%r15,%r8,8), %ymm5

    # Multiply and accumulate into %ymm1
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    addq $8, %r8
    subq $8, %rdx

.L_vector_check:
    cmpq $8, %rdx
    jge .L_vector_loop

    # Scalar cleanup for remaining 0-7 elements
    testq %rdx, %rdx
    jle .L_hadd

.L_scalar_loop:
    movq (%r14,%r8,8), %rax       # col[k]
    movsd (%r15,%r8,8), %xmm3     # val[k]
    movsd (%rbx,%rax,8), %xmm4    # x[col[k]]
    mulsd %xmm3, %xmm4
    # Alternate accumulation between ymm0 (xmm0) and ymm1 (xmm1) to keep ILP
    testb $1, %r8b
    jz .L_acc0
    addsd %xmm4, %xmm1            # accumulate to low lane of ymm1
    jmp .L_scalar_next
.L_acc0:
    addsd %xmm4, %xmm0            # accumulate to low lane of ymm0
.L_scalar_next:
    addq $1, %r8
    decq %rdx
    jg .L_scalar_loop

.L_hadd:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm2     # xmm2 = high 128 bits of ymm0
    vaddpd %xmm2, %xmm0, %xmm0        # xmm0 = low + high
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [sum0, sum0]

    # Horizontal sum of ymm1 (4 doubles) -> xmm1
    vextractf128 $1, %ymm1, %xmm2     # xmm2 = high 128 bits of ymm1
    vaddpd %xmm2, %xmm1, %xmm1        # xmm1 = low + high
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1 = [sum1, sum1]

    # Add sum1 to sum0
    vaddsd %xmm1, %xmm0, %xmm0

    # Store result
    vmovsd %xmm0, (%rbp,%r12,8)       # y[i] = sum
    jmp .L_next_row

.L_empty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%r12,8)       # y[i] = 0

.L_next_row:
    incq %r12
    jmp .L_outer_loop

.L_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
.Lmask:
    .quad -1, -1, -1, -1  # Mask for vgatherqpd (sign bit set = valid)

.section .text
.size spmv, .-spmv
