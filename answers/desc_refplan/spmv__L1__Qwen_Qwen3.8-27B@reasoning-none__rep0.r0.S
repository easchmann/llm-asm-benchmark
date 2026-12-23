# x86-64 assembly implementation of spmv
# Function: void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# System V calling convention: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y=stack arg at 8(%rsp)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y pointer from stack (7th argument)
    movq 8(%rsp), %r10        # r10 = y pointer

    # Save arguments in callee-friendly registers
    # rdi = nrows
    # rsi = ncols (not really needed for the computation, but let's keep it)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # r10 = y

    # We'll use:
    # rdi = row counter (remaining rows)
    # rdx = pointer to current rowptr[i]
    # r10 = pointer to current y[i]
    # rax = k (current non-zero index)
    # rsi = end (rowptr[i+1])
    # r11 = col[k]
    # xmm0 = sum for current row
    # r8 = val base pointer
    # r9 = x base pointer
    # rcx = col base pointer

    # Save the original rowptr pointer - we'll use rdx as pointer to rowptr[i]
    # Actually, rdx already points to rowptr, which is rowptr[0]
    # So rdx points to rowptr[0], rowptr[1], etc.

    # Loop over rows
row_loop:
    testq %rdi, %rdi
    jle end_row_loop

    # k = rowptr[i] (at rdx, which is &rowptr[i])
    movq (%rdx), %rax         # rax = rowptr[i] = start of non-zeros for row i
    movq 8(%rdx), %rsi        # rsi = rowptr[i+1] = end of non-zeros for row i

    # Initialize sum to 0.0
    xorps %xmm0, %xmm0

    # Inner loop: for k from rax to rsi-1
    testq %rax, %rax          # quick check if empty row (though need to compare with rsi)
    cmpq %rax, %rsi
    je store_row_result        # if rax == rsi, empty row, skip inner loop

inner_loop:
    cmpq %rax, %rsi
    jge store_row_result       # if k >= end, done

    # col_idx = col[k] = col_base + 8*k
    # col is at rcx, so col[k] is at rcx + 8*rax
    movq (%rcx, %rax, 8), %r11   # r11 = col[k]

    # val_k = val[k] = val_base + 8*k
    movsd (%r8, %rax, 8), %xmm1  # xmm1 = val[k]

    # x_col = x[col_idx] = x_base + 8*col_idx
    # x is at r9, so x[col_idx] is at r9 + 8*r11
    movsd (%r9, %r11, 8), %xmm1  # Wait, this overwrites xmm1!

    # Let me reconsider - I need to multiply val[k] * x[col[k]]
    # Load val[k] into xmm1
    movsd (%r8, %rax, 8), %xmm1   # xmm1 = val[k]
    # Load x[col[k]] into xmm0? No, xmm0 is the sum. Let me use a different approach.

    # Actually, let me reload properly:
    # xmm1 = val[k]
    # Need x[col[k]], multiply, add to xmm0

    # Load x[col[k]] - need a temp. Let's use xmm1 for the product.
    # xmm1 = val[k] * x[col[k]]

    # Redo:
    movq (%rcx, %rax, 8), %r11    # r11 = col[k]
    movsd (%r8, %rax, 8), %xmm1   # xmm1 = val[k]
    movsd (%r9, %r11, 8), %xmm0   # Hmm, this clobbers xmm0 (the sum)

    # I need a different strategy. Let me use xmm1 as temp:
    # sum is in xmm0
    # Load val[k] into xmm1
    # Load x[col[k]] into xmm1? No, I need to multiply them.
    # Let me load x[col[k]] first, then multiply by val[k]

    # Better approach:
    # r11 = col[k]
    # xmm1 = x[col[k]]
    # xmm1 *= val[k]
    # xmm0 += xmm1

    # Let me restart the inner loop body properly:
    # (The code above is broken, let me rewrite)

    # Actually I made a mess. Let me rewrite the whole thing cleanly.
    jmp .Lfix  # This is a placeholder, the actual code below replaces this

    # Let me restart from scratch in the actual assembly

# I'll write the complete correct version now

    .text
    .globl spmv
    .type spmv, @function

spmv:
    movq 8(%rsp), %r10        # r10 = y

    # rdi = nrows (row counter)
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x

row_loop:
    testq %rdi, %rdi
    jle end_rows

    # Load row boundaries
    movq (%rdx), %rax         # rax = rowptr[i] = k_start
    movq 8(%rdx), %rsi        # rsi = rowptr[i+1] = k_end

    # Initialize sum
    xorpd %xmm0, %xmm0

    # Inner loop
    cmpq %rax, %rsi
    jge store_y                # if k_start >= k_end, empty row

inner_loop:
    cmpq %rax, %rsi
    jge store_y

    # r11 = col[k]
    movq (%rcx, %rax, 8), %r11

    # xmm1 = val[k] * x[col[k]]
    movsd (%r8, %rax, 8), %xmm1      # xmm1 = val[k]
    movsd (%r9, %r11, 8), %xmm1      # Wait, this overwrites!

    # I keep making the same mistake. Let me think carefully.
    # I have:
    #   xmm0 = running sum
    #   I need to compute val[k] * x[col[k]] and add to xmm0
    #   I can use xmm1 as a temp
    #   Step 1: xmm1 = val[k]
    #   Step 2: load x[col[k]] into xmm1? No, that overwrites val[k]
    #   I need two registers for the two values, or multiply in place.
    #
    # Option: Load x[col[k]] into xmm1, then multiply by val[k] (loading val[k] into xmm0? no, xmm0 is sum)
    #
    # Let me use:
    #   xmm1 = x[col[k]]
    #   Then multiply xmm1 by val[k] (need to load val[k])
    #   But I can only have one value in xmm1 at a time...
    #
    # Actually: xmm1 = val[k], then I load x[col[k]] and multiply xmm1 by it?
    # movsd (%r8, %rax, 8), %xmm1  # xmm1 = val[k]
    # Then I need to multiply xmm1 by x[col[k]]. But how do I multiply without overwriting?
    # I can't do "xmulpd xmm1, [x+8*r11]" because that would overwrite xmm1 with x[col[k]], not multiply.
    #
    # mulpd/mulsd syntax: mulsd xmm1, [mem] multiplies xmm1 by [mem] and stores in xmm1.
    # So: xmm1 = val[k]; then mulsd xmm1, (%r9, %r11, 8) gives xmm1 = val[k] * x[col[k]]. Yes!

    movq (%rcx, %rax, 8), %r11       # r11 = col[k]
    movsd (%r8, %rax, 8), %xmm1      # xmm1 = val[k]
    mulsd (%r9, %r11, 8), %xmm1      # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0               # xmm0 += val[k] * x[col[k]]

    incq %rax
    jmp inner_loop

store_y:
    movsd %xmm0, (%r10)       # y[i] = sum

    # Advance pointers
    addq $8, %rdx              # rowptr -> next row
    addq $8, %r10             # y -> next element
    decq %rdi                  # rows remaining
    jmp row_loop

end_rows:
    ret

    .size spmv, .-spmv
