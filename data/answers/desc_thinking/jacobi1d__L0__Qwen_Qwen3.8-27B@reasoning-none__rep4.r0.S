    .globl jacobi1d
    .text
    .p2align 4
jacobi1d:
    # System V x86-64:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    #
    # We'll use:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B
    #
    # Save callee-saved registers if needed.
    # We'll use rax, rbx, rcx, rdx, rsi, rdi as we go but need to preserve
    # the original arguments. Let me think more carefully.
    #
    # Let's set up:
    #   Original args: tsteps, n, A, B in rdi, rsi, rdx, rcx
    # We need to preserve tsteps and n throughout, and A and B pointers.
    # 
    # Let's use:
    #   r8 = tsteps (or just rdi, but we'll modify it in loop)
    #   Actually, let's save them in callee-saved registers or just use
    #   the fact that we can reload from stack.
    #
    # Simpler approach: save the four arguments into callee-saved registers
    # or just be careful. Let me use:
    #   r12 = tsteps
    #   r13 = n
    #   r14 = A
    #   r15 = B
    #
    # And use rdi, rsi, rdx, rcx, r8, r9, r10, r11 as temporaries.
    #
    # Also need to preserve xmm registers if we use them (xmm6-xmm15 are
    # callee-saved, xmm0-xmm5 are caller-saved). We'll use xmm0-xmm5 and
    # maybe xmm6-xmm15 if we save/restore.
    #
    # Let me write a straightforward implementation.

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save original arguments
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Number of interior elements: n - 2
    # If n < 3, no work, but n >= 3 per spec.
    subq    $2, %r13        # r13 = n - 2 (number of interior elements to update)

    # Check if there are any interior elements
    cmpq    $0, %r13
    je      .Ldone          # if n <= 2, nothing to do (though n>=3)

    # Precompute 1.0/3.0
    movsd   .Linv3(%rip), %xmm0   # xmm0 = 1/3.0

.Lt_outer:
    # t loop: for t = 0 to tsteps-1
    # Current iteration count: we'll use r12 as counter, decrementing
    # Start with r12 = tsteps, loop while r12 > 0

    # Inner loop 1: for i = 1 to n-2, B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # i ranges from 1 to n-2 inclusive, so i = 1, 2, ..., n-2
    # That's n-2 iterations.
    # For each i:
    #   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    #   A[i-1] is at A + (i-1)*8
    #   A[i]   is at A + i*8
    #   A[i+1] is at A + (i+1)*8
    #   B[i]   is at B + i*8

    # Let's use a scalar loop for simplicity and correctness.
    # We could vectorize but let's keep it simple first.

    # i = 1, step by 1, until i = n-2 (inclusive), so loop count = n-2
    # We'll use r11 = i, starting at 1, incrementing to n-1 (exclusive upper)
    # Actually, i goes from 1 to n-2 inclusive. So:
    #   i = 1, 2, ..., n-2
    #   Number of iterations = n - 2

    # Let me use r10 as the index i, starting at 1, ending at n-1 (exclusive)
    # i.e., i < n-1, which means i <= n-2.

    # Actually, let's just use a counter:
    #   r10 = 0 (count from 0 to n-3, where actual i = r10 + 1)
    #   Or simpler: r10 = i, start at 1, stop when i >= n-1

    movq    $1, %r10        # i = 1

.Lb_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # A[i-1] = A + (i-1)*8 = A + (r10-1)*8
    # A[i]   = A + i*8 = A + r10*8
    # A[i+1] = A + (i+1)*8 = A + (r10+1)*8
    # B[i]   = B + i*8 = B + r10*8

    # A[i-1]
    leaq    -8(%r14, %r10), %r11   # r11 = A + (i-1)*8... wait
    # Actually: A + (i-1)*8 = A + i*8 - 8
    # Let me compute: r11 = A + i*8, then A[i-1] = [r11 - 8], A[i] = [r11], A[i+1] = [r11 + 8]

    # Better: let ptr_A_i = A + i*8
    # Then A[i-1] = *(ptr_A_i - 8)
    #      A[i]   = *(ptr_A_i)
    #      A[i+1] = *(ptr_A_i + 8)
    # B[i]   = *(B + i*8)

    # Compute ptr_A_i = A + i*8
    # r14 = A, r10 = i
    # ptr = r14 + r10*8

    # We can use lea or compute:
    movq    %r10, %r11
    salq    $3, %r11          # r11 = i * 8
    leaq    (%r14, %r11), %r11   # r11 = A + i*8

    # Load A[i-1], A[i], A[i+1]
    movsd   -8(%r11), %xmm1   # xmm1 = A[i-1]
    movsd   (%r11),   %xmm2   # xmm2 = A[i]
    movsd   8(%r11),  %xmm3   # xmm3 = A[i+1]

    # Sum: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1      # xmm1 = A[i-1] + A[i]
    addsd   %xmm3, %xmm1      # xmm1 = A[i-1] + A[i] + A[i+1]

    # Multiply by 1/3
    mulsd   %xmm0, %xmm1      # xmm1 = (sum) / 3

    # Store to B[i]
    # B[i] = B + i*8 = r15 + r11 (since r11 = i*8)
    movsd   %xmm1, (%r15, %r11)

    # Increment i
    incq    %r10
    # Loop while i < n-1, i.e., i <= n-2
    # n-1 = (n-2) + 1 = r13 + 1
    # So loop while r10 < r13 + 1, i.e., r10 <= r13
    cmpq    %r13, %r10
    jle     .Lb_loop          # if i <= n-2, continue

    # Inner loop 2: for i = 1 to n-2, A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    movq    $1, %r10        # i = 1

.La_loop:
    # Similar but read from B, write to A
    movq    %r10, %r11
    salq    $3, %r11          # r11 = i * 8
    leaq    (%r15, %r11), %r11   # r11 = B + i*8

    # Load B[i-1], B[i], B[i+1]
    movsd   -8(%r11), %xmm1   # xmm1 = B[i-1]
    movsd   (%r11),   %xmm2   # xmm2 = B[i]
    movsd   8(%r11),  %xmm3   # xmm3 = B[i+1]

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1

    # Multiply by 1/3
    mulsd   %xmm0, %xmm1

    # Store to A[i]
    # A[i] = A + i*8 = r14 + (i*8)
    # But r11 currently = B + i*8. We need A + i*8.
    # i*8 is the offset. Let me recompute or save i*8.
    # Actually, we can just compute: A + i*8 = r14 + (offset)
    # The offset is i*8. We had r11 = i*8 before we added r15. Let me redo.

    # Let me restructure: compute offset = i*8 first
    # offset = i * 8
    # Then B_ptr = B + offset, A_ptr = A + offset

    # I'll redo this more carefully.

    # Actually, let me just use a separate variable for offset.
    # Let me redo both loops with offset computed first.

    # For now, let me fix this loop:
    # We need A + i*8. i*8 was computed but we lost it. Let me recompute.
    movq    %r10, %r11
    salq    $3, %r11
    leaq    (%r14, %r11), %r11   # r11 = A + i*8
    movsd   %xmm1, (%r11)

    # Increment i
    incq    %r10
    cmpq    %r13, %r10
    jle     .La_loop

    # Decrement tsteps counter
    decq    %r12
    jne     .Lt_outer

    # Reload xmm0 for next time? No, we're done.
    # Actually xmm0 is caller-saved, no need to restore.

.Ldone:
    # Restore callee-saved registers
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.Linv3:
    .quad   0x3F55555555555555   # 1.0/3.0 = 0.3333...
