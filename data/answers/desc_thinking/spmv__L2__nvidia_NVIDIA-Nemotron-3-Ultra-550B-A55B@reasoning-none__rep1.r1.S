.section .text
.globl spmv
.type spmv, @function
spmv:
    # System V AMD64 ABI calling convention:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x
    # [rsp+8] = y (7th argument on stack)

    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14       # r14 = nrows
    movq %rdx, %r15       # r15 = rowptr
    movq %rcx, %r13       # r13 = col
    movq %r8, %r12        # r12 = val
    movq %r9, %rbx        # rbx = x
    movq 16(%rbp), %r9    # r9 = y (7th argument at rbp+16)

    # Registers now:
    # r14 = nrows
    # r15 = rowptr
    # r13 = col
    # r12 = val
    # rbx = x
    # r9 = y
    # r10, r11 available for row index and loop counters (callee-saved, already saved)
    # r8, rdx, rsi, rdi, rcx available as caller-saved temporaries

    testq %r14, %r14
    jle .L_end

    xorq %r10, %r10       # r10 = row index i = 0

.L_outer_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq (%r15, %r10, 8), %r11     # r11 = rowptr[i] (start index)
    movq 8(%r15, %r10, 8), %r8     # r8 = rowptr[i+1] (end index)

    # Compute count = end - start
    subq %r11, %r8                 # r8 = count (number of non-zeros in row)
    jle .L_row_done                # If count <= 0, skip row (empty row)

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0             # xmm0 = sum

    # Set up pointers for this row
    leaq (%r13, %r11, 8), %r11     # r11 = &col[rowptr[i]]
    leaq (%r12, %r11, 8), %r12     # WRONG: r12 is val base, r11 is now col pointer.
    # Fix: use original val base (%r12) and start index (need to save it).
    # r11 held start index before leaq. Let's recompute val pointer.
    # We have start index in... we overwrote r11.
    # Save start index in a register before modifying r11.
    # Use r8 for count, but we need start index for val pointer.
    # r8 = count. r11 = start index (before leaq).
    # Let's load start index again or save it.
    movq (%r15, %r10, 8), %r11     # r11 = rowptr[i] (start index)
    leaq (%r13, %r11, 8), %r11     # r11 = &col[start]
    leaq (%r12, %r11, 8), %r12     # r12 = &val[start]  (r12 was val base, r11 is start index*8? No.)
    # r12 is val base address. r11 is start index (element count).
    # &val[start] = val_base + start_index * 8.
    # r11 holds start_index. leaq (%r12, %r11, 8), %r12 -> r12 = val_base + r11*8. Correct.
    # Now r11 = &col[start], r12 = &val[start], r8 = count.

    # Unrolled by 2 scalar loop for ILP
    xorpd %xmm1, %xmm1        # sum2 = 0

    cmpq $2, %r8
    jl .L_scalar_remainder    # Handle count 0 or 1 (0 already handled by jle above, so count=1)

.L_unrolled_loop:
    # Iteration 1
    movq (%r11), %rdx         # idx1 = *col_ptr
    movsd (%r12), %xmm2       # v1 = *val_ptr
    movsd (%rbx, %rdx, 8), %xmm3  # xv1 = x[idx1]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm0        # sum1 += v1*xv1

    # Iteration 2
    movq 8(%r11), %rdx        # idx2 = *col_ptr
    movsd 8(%r12), %xmm2      # v2 = *val_ptr
    movsd (%rbx, %rdx, 8), %xmm3  # xv2 = x[idx2]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1        # sum2 += v2*xv2

    addq $16, %r11            # col_ptr += 2
    addq $16, %r12            # val_ptr += 2
    subq $2, %r8              # count -= 2
    cmpq $2, %r8
    jge .L_unrolled_loop

    # Combine sums
    addsd %xmm1, %xmm0        # sum1 += sum2

    # Handle remainder (count = 0 or 1)
    testq %r8, %r8
    je .L_row_done

.L_scalar_remainder:          # count == 1
    movq (%r11), %rdx
    movsd (%r12), %xmm1
    movsd (%rbx, %rdx, 8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

.L_row_done:
    # Store sum to y[i]
    movsd %xmm0, (%r9, %r10, 8)

    incq %r10
    cmpq %r14, %r10
    jne .L_outer_loop

.L_end:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size spmv, .-spmv
