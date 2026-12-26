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
    # Process 4 elements per iteration using two independent chains
    # Chain 0: indices at k, k+2
    # Chain 1: indices at k+1, k+3
    # We load 4 indices, but process as two separate 2-element gathers for better throughput
    # However, vgatherqpd loads 4 elements. We'll use it for 4 elements on one accumulator.
    # To utilize two accumulators, we interleave iterations or use scalar for second chain.
    # Simpler: Use one vector accumulator for 4 elements, unroll by 2 (8 elements) with two accumulators.

    # Load 4 column indices (64-bit each) into ymm2
    vmovdqu (%r14,%r8,8), %ymm2

    # Set mask bits for vgatherqpd (sign bit of each qword = 0 for valid)
    # Indices are non-negative, so sign bits are already 0.

    # Gather 4 x values
    vgatherqpd (%rbx,%ymm2,8), %ymm3

    # Load 4 matrix values
    vmovupd (%r15,%r8,8), %ymm4

    # Multiply and accumulate into ymm0
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %r8
    subq $4, %rdx

.L_vector_check:
    cmpq $4, %rdx
    jge .L_vector_loop

    # Scalar cleanup for remaining 0-3 elements
    testq %rdx, %rdx
    jle .L_hadd

.L_scalar_loop:
    movq (%r14,%r8,8), %rax       # col[k]
    movsd (%r15,%r8,8), %xmm3     # val[k]
    movsd (%rbx,%rax,8), %xmm4    # x[col[k]]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0            # accumulate to low lane of ymm0
    addq $1, %r8
    decq %rdx
    jg .L_scalar_loop

.L_hadd:
    # Horizontal sum of ymm0 (4 doubles)
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = [s2, s3]
    vaddpd %xmm1, %xmm0, %xmm0        # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [s0+s2+s1+s3, s1+s3+s0+s2] (both lanes have total sum)
    vpermilpd $1, %xmm0, %xmm1        # swap lanes (not strictly needed, sum is in both)
    # Extract final scalar sum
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

.size spmv, .-spmv
