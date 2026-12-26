	.text
	.globl spmv
	.type spmv, @function

spmv:
    # System V calling convention:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [rsp+8] = y (7th argument)

    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # After 6 pushes (48 bytes), the original stack layout:
    # Original [rsp] = return address
    # Original [rsp+8] = y
    # Now: [rsp+48] = return address, [rsp+56] = y
    # Wait, let me reconsider. At function entry (before prologue):
    #   [rsp]     = return address
    #   [rsp+8]   = 7th argument (y)
    # After 6 pushq instructions, rsp is decreased by 48.
    # So the original [rsp] is now at [rsp+48], and original [rsp+8] is at [rsp+56].
    # So y is at [rsp+56] after the pushes.

    movq 56(%rsp), %rbp      # y -> %rbp
    movq %rdi, %r12          # nrows -> %r12
    movq %rdx, %r13          # rowptr -> %r13
    movq %rcx, %r14          # col -> %r14
    movq %r8,  %r15          # val -> %r15
    movq %r9,  %rbx          # x -> %rbx

    # Outer loop: i from 0 to nrows-1
    # %r11 will be the outer loop index i
    movq $0, %r11

outer_loop:
    cmpq %r12, %r11
    jge  done

    # Load start = rowptr[i] and end = rowptr[i+1]
    movq (%r13, %r11, 8), %r10       # r10 = rowptr[i] = start
    movq 8(%r13, %r11, 8), %r8       # r8 = rowptr[i+1] = end

    # If start == end, y[i] = 0.0
    cmpq %r10, %r8
    je   empty_row

    # Non-empty row: compute sum
    # Initialize accumulator with 0.0
    movsd $0.0, %xmm0
    # Wait, in AT&T syntax, to load a double constant 0.0 into %xmm0:
    # We can use: xorpd %xmm0, %xmm0  (sets both elements to 0.0)
    xorpd %xmm0, %xmm0

    # Inner loop: k from start to end-1
    # %r10 is start, %r8 is end
    # We'll use %r10 as k and increment it
    # But we need a separate counter. Let's use %r10 as k.
    # Initialize k = start
    movq %r10, %r10  # k = start (r10 already has start)

inner_loop:
    cmpq %r8, %r10
    jge  end_row

    # Load column index: c = col[k]
    movq (%r14, %r10, 8), %r9        # r9 = col[k]

    # Load value: v = val[k]
    movsd (%r15, %r10, 8), %xmm1     # xmm1 = val[k]

    # Load x[c]
    movsd (%rbx, %r9, 8), %xmm2      # xmm2 = x[c]

    # Multiply: xmm1 * xmm2
    mulsd %xmm2, %xmm1

    # Accumulate: xmm0 += xmm1
    addsd %xmm1, %xmm0

    # Increment k
    incq %r10

    jmp  inner_loop

end_row:
    # Store result: y[i] = s
    movsd %xmm0, (%rbp, %r11, 8)

    # Next row
    incq %r11
    jmp  outer_loop

empty_row:
    # y[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbp, %r11, 8)

    incq %r11
    jmp  outer_loop

done:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

	.size spmv, .-spmv
