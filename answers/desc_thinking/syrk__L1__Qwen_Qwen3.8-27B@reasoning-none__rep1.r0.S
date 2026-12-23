    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    # rdi = n
    # rsi = m
    # rdx = alpha
    # rcx = beta
    # r8  = C (double*)
    # r9  = A (const double*)

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movq    %r8, %r14       # r14 = C
    movq    %r9, %r15       # r15 = A
    movsd   %rdx, %xmm6     # xmm6 = alpha
    movsd   %rcx, %xmm7     # xmm7 = beta

    # If n == 0, nothing to do (though problem says n >= 1)
    cmpq    $0, %r12
    jle     .L_done

    # We'll iterate over rows i from 0 to n-1
    # For each row i, we need to compute:
    #   C[i][j] = beta * C[i][j] + alpha * dot(A[i,:], A[j,:])  for j = 0..i
    #
    # Let's think about this more carefully.
    # For a fixed i, we need to compute for j = 0, 1, ..., i:
    #   dot_ij = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    #
    # We can load A[i] into registers and then for each j, load A[j] and compute the dot product.
    # But m is variable, so we need a loop over k.
    #
    # Alternatively, we can restructure: for each i, load the row A[i] into an array of XMM registers
    # (or just keep it in memory and reload). Since m is runtime, we'll need to handle arbitrary m.
    #
    # Let's do: for each i (0 to n-1):
    #   for each j (0 to i):
    #     compute dot product of A[i,:] and A[j,:]
    #     C[i][j] = beta * C[i][j] + alpha * dot
    #
    # The dot product computation for two rows of length m:
    #   dot = 0
    #   for k = 0 to m-1:
    #     dot += A[i][k] * A[j][k]
    #
    # This is O(n^2 * m) in total, which is inherent to the problem.
    #
    # Let's optimize the inner dot product using SSE2/AVX.
    # We can load multiple doubles at once. With AVX, we can load 4 doubles (32 bytes) at a time.
    #
    # For the dot product, let's process 4 doubles at a time using AVX.
    # But we need to be careful about alignment. The problem doesn't guarantee alignment.
    # We can use unaligned loads.
    #
    # Let me restructure:
    #
    # Outer loop: i = 0 to n-1
    #   Inner loop: j = 0 to i
    #     Compute dot = dot(A[i], A[j])
    #     C[i][j] = beta * C[i][j] + alpha * dot
    #
    # For computing the dot product of two rows, each of length m:
    #   We'll use a loop that processes 4 doubles at a time (using AVX 256-bit registers).
    #
    # Let's use AVX with 4 doubles per iteration.
    # We need 4 YMM registers for the accumulated partial products? No, we can do:
    #   Load 4 elements from A[i] into ymm0
    #   Load 4 elements from A[j] into ymm1
    #   ymm0 = ymm0 * ymm1
    #   Add to accumulator (another ymm register)
    # After the loop, reduce the 4 lanes of the accumulator to a scalar.
    #
    # Let's use:
    #   ymm0, ymm1 for loads
    #   ymm2 for accumulator (4 doubles)
    #
    # Actually, we need to be careful. Let's use:
    #   ymm0: A[i] chunk
    #   ymm1: A[j] chunk
    #   ymm2: accumulator (initialized to zero)
    #
    # After the loop, reduce ymm2 to get the scalar dot product.

    # Pre-compute: C row offset for row i is i * n * 8 bytes
    # A row offset for row i is i * m * 8 bytes

    # Main loop over i
    xorl    %ecx, %ecx        # ecx = i (row index for C and A row i)

.L_i_loop:
    # i = ecx
    # We need to process j = 0 to i
    # C[i][j] is at C + i*n + j
    # A[i] is at A + i*m
    # A[j] is at A + j*m

    # Compute pointer to A[i]
    movq    %r13, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    addq    %r15, %rax        # rax = &A[i][0]

    # Compute pointer to C[i][0]
    movq    %r12, %rbx
    imulq   %rcx, %rbx
    shlq    $3, %rbx
    addq    %r14, %rbx        # rbx = &C[i][0]

    # Now loop over j = 0 to i
    xorl    %edx, %edx        # edx = j

.L_j_loop:
    # j = edx
    # We need to compute dot = dot(A[i], A[j])
    # A[i] is at rax
    # A[j] is at &A[j*m]

    # Compute pointer to A[j]
    movq    %r13, %r11
    imulq   %rdx, %r11
    shlq    $3, %r11
    addq    %r15, %r11        # r11 = &A[j][0]

    # Compute dot product of A[i] (at rax) and A[j] (at r11) of length m (r13)
    # Result in xmm0 (or we can use a YMM register and then extract)

    # Let's use AVX: process 4 doubles at a time
    # Initialize accumulator
    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0 (accumulator for 4 partial sums)

    # Pointer to A[i] current = rax, A[j] current = r11
    # Count = m = r13

    movq    %r13, %r10          # r10 = remaining elements
    xorq    %r9, %r9           # r9 = k index (we'll use it for offset calculation, but let's just use pointers)

    # Let's use r10 as the count of remaining 4-element groups? No, let's just do a standard loop.
    # Actually, let's process 4 at a time and handle the remainder.

    # Number of full 4-element groups
    movq    %r10, %r9
    shrq    $2, %r9             # r9 = m / 4 (number of full groups)

    # Pointer registers: rax for A[i], r11 for A[j]
    # We'll increment them by 32 bytes each iteration

    # Process full 4-element groups
    testq   %r9, %r9
    je      .L_dot_rem          # jump to remainder if no full groups

.L_dot_loop:
    vmovupd (%rax), %ymm0       # load 4 doubles from A[i]
    vmovupd (%r11), %ymm1       # load 4 doubles from A[j]
    vmulpd  %ymm1, %ymm0, %ymm0 # ymm0 = element-wise product
    vaddpd  %ymm0, %ymm2, %ymm2 # accumulate
    addq    $32, %rax
    addq    $32, %r11
    decq    %r9
    jnz     .L_dot_loop

.L_dot_rem:
    # Handle remaining elements: m % 4 elements
    movq    %r10, %r9
    andq    $3, %r9             # r9 = m % 4

    testq   %r9, %r9
    je      .L_dot_done

.L_dot_rem_loop:
    # Load one double from A[i] and A[j], multiply, add to ymm2
    # We'll add to the first lane (xmm2 low)
    movsd   (%rax), %xmm0
    movsd   (%r11), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2        # add to low double of ymm2
    addq    $8, %rax
    addq    $8, %r11
    decq    %r9
    jnz     .L_dot_rem_loop

.L_dot_done:
    # Reduce ymm2 (4 doubles) to a single double in xmm0
    # Extract the 4 doubles and sum them
    movapd  %ymm2, %ymm0        # ymm0 = ymm2
    # Unpack and add: we want ymm2[0]+ymm2[1]+ymm2[2]+ymm2[3]
    # Step 1: add ymm2[2:3] to ymm2[0:1] and ymm2[0:1] to ymm2[2:3]? 
    # Standard reduction:
    #   vextractf128 $1, ymm2, xmm0  # xmm0 = ymm2[2:3]
    #   vmovhlps     ymm2, xmm1      # xmm1 = ymm2[1:3] (wait, that's not right)
    # Let me do it properly:
    #   We want to sum all 4 elements.
    #   Move ymm2 to a memory location? Or use shuffle.
    #
    # Better approach:
    #   vextractf128 $1, %ymm2, %xmm0   # xmm0 = [elem2, elem3]
    #   vextractf128 $0, %ymm2, %xmm1   # xmm1 = [elem0, elem1]
    #   # Now add high and low:
    #   vmovshdup %xmm0, %xmm2           # xmm2 = [elem3, elem3] (dup high)
    #   vpaddsd %xmm0, %xmm2             # xmm2 = [elem2+elem3, elem2+elem3] (wait, no)
    #
    # Let me just do a simple pairwise sum:
    vextractf128 $1, %ymm2, %xmm0    # xmm0 = [a2, a3]
    vextractf128 $0, %ymm2, %xmm1    # xmm1 = [a0, a1]
    # Add corresponding elements: [a0+a2, a1+a3]
    vaddpd  %xmm0, %xmm1, %xmm1      # xmm1 = [a0+a2, a1+a3]
    # Now sum the two elements in xmm1
    # Use movhlps to get high element, then add
    movhlps %xmm1, %xmm0             # xmm0 = [a1+a3, a1+a3] (dup high)
    vpaddsd %xmm1, %xmm0             # xmm0 = [a0+a2+a1+a3, a0+a2+a1+a3]
    # Now xmm0 has the sum in the low element
    # Extract low double
    movlpd  %xmm0, %xmm0             # xmm0 = [sum, sum] (low is sum)

    # Now xmm0 has the dot product
    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at rbx + j*8

    movq    %rdx, %r11
    shlq    $3, %r11
    addq    %rbx, %r11               # r11 = &C[i][j]

    movsd   (%r11), %xmm1            # load C[i][j]
    mulsd   %xmm7, %xmm1             # xmm1 = beta * C[i][j]
    mulsd   %xmm6, %xmm0             # xmm0 = alpha * dot
    addsd   %xmm1, %xmm0             # xmm0 = result
    movsd   %xmm0, (%r11)            # store back

    # Next j
    incq    %rdx
    cmpq    %rcx, %rdx
    jle     .L_j_loop

    # Next i
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .L_i_loop

.L_done:
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
