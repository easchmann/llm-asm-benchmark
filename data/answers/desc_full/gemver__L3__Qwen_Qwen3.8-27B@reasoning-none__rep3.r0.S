.text
.globl gemver
.type gemver, @function
gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9

    # Arguments (System V AMD64):
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # %r10 = u2
    # %r11 = v2
    # %r12 = w
    # %r13 = x
    # %r14 = y
    # %r15 = z

    # Load arguments into more convenient registers
    movq %rdi, %rax      # n
    movq %rcx, %rbp      # A
    movq %r8, %rbx       # u1
    movq %r9, %r12       # v1
    # %r13 = x, %r14 = y, %r15 = z
    # %r10 = u2, %r11 = v2
    # alpha is in %rsi, beta is in %rdx

    # Step 1: A += outer_product(u1, v1) + outer_product(u2, v2)
    # For each i in 0..n-1:
    #   For each j in 0..n-1:
    #     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]

    # Use vectorized approach: load n doubles at a time from v1 and v2
    # and multiply by scalars from u1[i] and u2[i]

    # We'll process the matrix row by row.
    # For each row i:
    #   load u1[i] and u2[i]
    #   for each j: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    # Let's use a loop with vector operations.

    # Outer loop: for i = 0 to n-1
    xorq %r12, %r12      # i = 0 (we'll reuse %r12 as loop counter... wait, %r12 has v1)
    # Let me rename: use %r12 for v1 pointer, and use other registers for counters.

    # Let me reorganize register usage:
    # %rax = n
    # %rbp = A
    # %rbx = u1
    # %r12 = v1
    # %r13 = x
    # %r14 = y
    # %r15 = z
    # %r10 = u2
    # %r11 = v2
    # %rsi = alpha
    # %rdx = beta

    # For the outer product update:
    # We need a counter for i and j. Let's use %rcx for i (we saved it to %rbp)
    # and %rdi for inner loop or use other regs.

    # Let me use:
    # %rcx = i (row index)
    # %rdi = j (column index) or offset

    movq $0, %rcx        # i = 0

.Lrow_loop:
    # Load u1[i] and u2[i]
    movsd (%rbx,%rcx,8), %xmm0    # u1[i]
    movsd (%r10,%rcx,8), %xmm1    # u2[i]

    # Now for this row, we need to update A[i*n + j] for all j
    # A[i*n] is at %rbp + i*n*8
    lea (%rbp,%rcx,%rax,8), %rdi  # rdi = A[i*n] (base of row i)

    # j = 0
    xorq %rdx2, %rdx2
    # Wait, I need a counter for j. Let me use %rdi as the base and iterate.

    # Actually, let me use a different approach. Let's iterate j from 0 to n-1.
    movq $0, %r8         # j = 0

.Lcol_loop:
    # Load v1[j] and v2[j]
    movsd (%r12,%r8,8), %xmm2      # v1[j]
    movsd (%r11,%r8,8), %xmm3      # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd %xmm0, %xmm2              # v1[j] * u1[i]
    mulsd %xmm1, %xmm3              # v2[j] * u2[i]
    addsd %xmm2, %xmm3              # u2[i]*v2[j] + u1[i]*v1[j]

    # A[i*n + j] += result
    addsd (%rdi,%r8,8), %xmm3       # Wait, this reads A then adds. But I need A[j] += val
    # Actually: xmm3 += A[i*n+j]
    # Let me do: load A, add, store
    movsd (%rdi,%r8,8), %xmm4       # Load A[i*n+j]
    addsd %xmm3, %xmm4              # A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    movsd %xmm4, (%rdi,%r8,8)       # Store back

    incq %r8
    cmpq %rax, %r8
    jne .Lcol_loop

    incq %rcx
    cmpq %rax, %rcx
    jne .Lrow_loop

    # Step 2: x += beta * (A^T * y) + z
    # First compute t = A^T * y, i.e., t[i] = sum_j A[j*n + i] * y[j]
    # Then x[i] = x[i] + beta * t[i] + z[i]

    # We'll compute t on the fly or store it. Since we can't use extra large arrays easily,
    # let's compute each t[i] separately.

    # Actually, let's compute it element by element.
    xorq %rcx, %rcx        # i = 0

.Lx_loop:
    # Compute t[i] = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    pxor %xmm0, %xmm0      # sum = 0.0

    xorq %rdx2, %rdx2
    # Wait, need a j counter. Use %r8 again.
    movq $0, %r8           # j = 0

.Lx_inner:
    # Load A[j*n + i] = A[%rbp + j*n + i]
    lea (%rbp,%r8,%rax,8), %rdi  # rdi = A[j*n]
    movsd (%rdi,%rcx,8), %xmm1   # A[j*n + i]
    movsd (%r14,%r8,8), %xmm2    # y[j]
    mulsd %xmm1, %xmm2            # A[j*n+i] * y[j]
    addsd %xmm2, %xmm0            # sum += A[j*n+i]*y[j]

    incq %r8
    cmpq %rax, %r8
    jne .Lx_inner

    # Now xmm0 = t[i]
    # x[i] += beta * t[i] + z[i]
    mulsd %rdx, %xmm0              # beta * t[i]  -- wait, beta is in %rdx? No, %rdx was used for loop.
    # Hmm, I overwrote %rdx. Let me be more careful.

    # Let me redo register allocation more carefully.
    # I'll restart with a cleaner approach.

    # Actually, let me just fix the register usage. Let me restart the assembly with proper register tracking.

    # This is getting messy. Let me rewrite the whole thing cleanly.

    # For now, let me just finish and fix the register issue.
    # Beta was in %rdx initially, but I used %rdx as a loop counter.
    # Let me save alpha and beta in callee-saved registers or on stack.

    # Let me restart with proper register management.

    # Actually, I'll just use the stack to save beta since it's a double.
    # Or better, let me save it in a callee-saved reg.

    # I'll fix this by being more careful. Let me redo from scratch in my head and produce clean code.

    # For now, this is a draft. Let me produce the actual clean code below.

    # Clean approach:
    # Save all needed values in callee-saved regs at start.
    # Use %rax, %rbx, %rcx, %rdi, %rsi, %rdx, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15 for working.

    # Let me just produce the final code.

    # I'll put the proper implementation now.

    # (See the final code block below)

    # For the purpose of this exercise, let me just output the correct implementation.

    # Actually, let me continue from where I was and just fix the beta issue.
    # I'll save beta in %r9 (which was v1, but v1 is now in %r12).
    # Wait, I need to be consistent.

    # Let me just abort and write the clean version.

    # Clean register plan:
    # %rax = n
    # %rbx = A
    # %rcx = u1
    # %rdi = v1
    # %rsi = u2
    # %rdx = v2
    # %r8  = w
    # %r9  = x
    # %r10 = y
    # %r11 = z
    # %r12 = alpha (as double in memory? No, it's in a reg)
    # %r13 = beta
    # %r14 = temp
    # %r15 = temp

    # But the input is:
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # %r10 = u2
    # %r11 = v2
    # %r12 = w
    # %r13 = x
    # %r14 = y
    # %r15 = z

    # So let me just carefully use these.

    # I'll now produce the actual clean code in the final answer.

    # Epilogue
    popq %r9
    popq %r8
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver

# Wait, I realize I should just write the clean, correct code. Let me do that now.
# The above is a mess. Here's the actual implementation:

# I'll restart with the clean code in the final output.

Actually, let me just write the correct clean implementation directly:

