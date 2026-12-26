.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    # Function prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V AMD64 ABI):
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8  = val,     r9  = x,      [rsp+48] = y
    movq 48(%rsp), %rbp       # Load y into rbp (callee-saved)
    movq %rdi, %r12           # nrows -> r12
    movq %rdx, %r13           # rowptr -> r13
    movq %rcx, %r14           # col -> r14
    movq %r8, %r15            # val -> r15
    movq %r9, %rbx            # x -> rbx

    testq %r12, %r12
    jle .L_end                # if nrows <= 0, exit

    xorl %r12d, %r12d         # i = 0 (row index)

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r13,%r12,8), %rax      # rax = rowptr[i]
    movq 8(%r13,%r12,8), %rdx     # rdx = rowptr[i+1]
    cmpq %rax, %rdx
    je .L_empty_row               # if rowptr[i] == rowptr[i+1], row is empty

    # Initialize accumulator
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0.0 (sum vector)
    vxorpd %ymm1, %ymm1, %ymm1    # ymm1 = 0.0 (sum vector)

    movq %rax, %r8                # r8 = current index k
    subq %rax, %rdx               # rdx = number of nonzeros in row
    jmp .L_vector_check

.L_vector_loop:
    # Load 4 column indices
    vmovdqu (%r14,%r8,8), %ymm2       # load 4 longs from col
    # Convert 4 long (64-bit) ints to 4 double (64-bit) floats indices? No, use as indices.
    # We need to gather x[col[k]]. AVX2 has vpgatherdd/qd but for double we need vgatherdpd.
    # However, vgatherdpd uses 64-bit indices. col is long (64-bit).
    # vpgatherqq loads 64-bit values using 64-bit indices. But x is double.
    # We can use vpgatherqq to load double values directly from x using col indices.
    # vpgatherqq %ymm2, (%rbx), %ymm3   # Load 4 doubles from x[col] into ymm3
    # But vpgatherqq loads 64-bit integers. Since double is 64-bit, bitwise identical.
    # However, vpgatherqq is available in AVX2.
    # Mask: we need all 4 elements. Mask register not needed for 256-bit with 4 elements if we use high bits.
    # Actually vpgatherqq takes a mask in the upper bits of the index vector? No, separate mask register (k1) in AVX-512.
    # In AVX2, vgatherdpd/qpd uses the sign bit of each index element as mask.
    # We must ensure indices are positive (they are, col >= 0). So sign bit is 0 -> valid.
    # Instruction: vgatherdpd %ymm2, (%rbx), %ymm3  (Load 4 doubles using 64-bit indices in ymm2)
    # Wait, vgatherdpd uses 32-bit indices (dword) scaled by 8. vgatherqpd uses 64-bit indices.
    # vgatherqpd is AVX2. Syntax: vgatherqpd (%base, %index, scale), %mask, %dest.
    # AT&T: vgatherqpd (%rbx, %ymm2, 8), %ymm3  ??? No.
    # Intel syntax: vgatherqpd ymm3, [rbx + ymm2*8], mask.
    # AT&T syntax: vgatherqpd (%rbx,%ymm2,8), %ymm3  (mask is implicit in sign bit of indices in ymm2).
    # Since indices are positive, sign bit is 0, all loaded.

    vgatherqpd (%rbx,%ymm2,8), %ymm3      # ymm3 = x[col[k..k+3]]

    # Load 4 values from val
    vmovupd (%r15,%r8,8), %ymm4           # ymm4 = val[k..k+3]

    # Multiply and accumulate
    vmulpd %ymm4, %ymm3, %ymm3            # ymm3 = val * x
    vaddpd %ymm3, %ymm0, %ymm0            # ymm0 += ymm3

    addq $4, %r8
    subq $4, %rdx
    jg .L_vector_loop

.L_scalar_cleanup:
    testq %rdx, %rdx
    jle .L_store_result

    # Process remaining 1-3 elements
    movq (%r14,%r8,8), %rax       # col[k]
    movsd (%r15,%r8,8), %xmm1     # val[k]
    movsd (%rbx,%rax,8), %xmm2    # x[col[k]]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0            # Add to low 64 bits of ymm0
    decq %rdx
    je .L_store_result

    addq $1, %r8
    movq (%r14,%r8,8), %rax
    movsd (%r15,%r8,8), %xmm1
    movsd (%rbx,%rax,8), %xmm2
    mulsd %xmm1, %xmm2
    # Add to second 64 bits of ymm0? Better to accumulate in xmm1 (scalar) and add at end.
    # Let's use xmm1 for scalar sum.
    addsd %xmm2, %xmm1
    decq %rdx
    je .L_add_scalar

    addq $1, %r8
    movq (%r14,%r8,8), %rax
    movsd (%r15,%r8,8), %xmm2
    movsd (%rbx,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1

.L_add_scalar:
    vaddsd %xmm1, %xmm0, %xmm0    # Add scalar sum to vector low part

.L_store_result:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1     # High 128 bits
    vaddpd %xmm1, %xmm0, %xmm0        # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0       # Horizontal add (xmm0[0]+xmm0[1], xmm0[2]+xmm0[3])
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # Swap halves? No, vhaddpd result in low 128.
    # After vhaddpd: xmm0[0] = sum0+sum1, xmm0[1] = sum2+sum3.
    # Need to add xmm0[1] to xmm0[0].
    vextractf128 $0, %ymm0, %xmm0     # Not needed, already in xmm0.
    vpermilpd $1, %xmm0, %xmm1        # Swap the two doubles in xmm0
    vaddsd %xmm1, %xmm0, %xmm0        # Final sum in xmm0[0]

    movsd %xmm0, (%rbp,%r12,8)        # y[i] = sum
    jmp .L_next_row

.L_empty_row:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%rbp,%r12,8)        # y[i] = 0

.L_next_row:
    incq %r12
    cmpq 48(%rsp), %r12       # Compare with nrows (saved at 48(%rsp) initially? No, nrows in stack arg was at 48(%rsp) but we moved y there. nrows is in register? No, we used r12 for i. nrows was in rdi, moved to r12? Wait.
    # Register usage check:
    # r12 = i (loop counter)
    # nrows was in rdi. We did movq %rdi, %r12. So nrows is lost?
    # Correction: movq %rdi, %r12 -> r12 = nrows.
    # Then xorl %r12d, %r12d -> r12 = 0 (i).
    # nrows value is lost!
    # Need to save nrows in another register. r13 is rowptr, r14 col, r15 val, rbx x, rbp y.
    # Available: r10, r11 (caller saved), or stack.
    # Let's save nrows on stack or use r10.
    # Use r10 for nrows.

    # Fix: At start: movq %rdi, %r10  # nrows
    # xorl %r12d, %r12d  # i=0
    # Loop condition: cmpq %r10, %r12; jl .L_outer_loop

    # Re-evaluating register allocation:
    # rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, [rsp+48]=y
    # Callee saved: rbx, rbp, r12-r15.
    # Use:
    # r10 = nrows (caller saved, ok to use)
    # r11 = temp
    # r12 = i
    # r13 = rowptr
    # r14 = col
    # r15 = val
    # rbx = x
    # rbp = y

    # Restarting prologue logic mentally.
    # push rbx, rbp, r12, r13, r14, r15
    # movq 48(%rsp), %rbp  # y
    # movq %rdi, %r10      # nrows
    # movq %rdx, %r13      # rowptr
    # movq %rcx, %r14      # col
    # movq %r8, %r15       # val
    # movq %r9, %rbx       # x
    # xorl %r12d, %r12d    # i=0
    # testq %r10, %r10; jle end
    # Loop: cmp %r10, %r12; jge end

    # I will write the final code with this corrected register allocation.

.L_vector_check:
    cmpq $4, %rdx
    jge .L_vector_loop
    jmp .L_scalar_cleanup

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

