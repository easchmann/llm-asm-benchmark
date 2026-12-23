.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi: m
    # rsi: n
    # rdx: A (const double *)
    # rcx: s (double *)
    # r8:  q (double *)
    # r9:  p (const double *)
    # [rsp+8]: r (const double *)

    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp

    # Load r pointer from stack
    mov r12, [rbp+8]      # r vector

    # Register assignments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # r12 = r

    # Compute q = A * p
    # for i = 0 to n-1:
    #   q[i] = sum_j A[i*m+j] * p[j]

    # Compute s = A^T * r
    # for j = 0 to m-1:
    #   s[j] = sum_i A[i*m+j] * r[i]

    # Use SIMD: process 4 doubles at a time for the inner loop
    # We'll do scalar for simplicity but use SSE2 for loading/storing

    # Let's do a combined approach:
    # For each row i:
    #   load r_i = r[i]
    #   for each column j (4 at a time):
    #     load A[i*m+j..j+3] (4 doubles)
    #     load p[j..j+3] (4 doubles)
    #     load r_i (scalar, broadcast to 4)
    #     q_acc[i] += A_row * p_col (need to accumulate per-element into q[i])
    #     s_col += A_row * r_i (accumulate per-column into s[j..j+3])

    # Actually, let's restructure for better vectorization:
    # s[j] accumulates over i. We can keep 4 accumulators for s in SIMD registers.
    # But q[i] is a single scalar per row.

    # Let's do:
    # Outer loop over i (rows):
    #   For each row i:
    #     q_i_acc = 0 (scalar)
    #     For j in chunks of 4:
    #       Load A[i*m+j : i*m+j+3] into xmm0
    #       Load p[j : j+3] into xmm1
    #       Multiply: xmm2 = xmm0 * xmm1
    #       q_i_acc += sum(xmm2)  -- this requires horizontal add
    #       Load r[i] into xmm3 (broadcast)
    #       xmm4 = xmm0 * xmm3
    #       s[j:j+3] += xmm4

    # This is getting complex. Let's do simpler: separate passes.

    # Pass 1: q = A * p (dot product of each row with p)
    # Use scalar for now, but optimize with SIMD where possible.

    # Let me just do clean scalar loops with SSE2 for loads/stores.

    # Actually, let's do it properly with inner loop vectorized by 4.

    # Pass 1: compute q[i] = dot(A_row_i, p) for i=0..n-1
    mov r13, 0            # i
.Lq_outer:
    cmp r13, rsi          # compare i with n
    jge .Lq_outer_done

    # Initialize accumulator for q[i] (scalar)
    xorps xmm0, xmm0

    # Inner loop over j, 4 at a time
    mov r14, 0            # j
    # First handle the main body (j from 0 to m-4 step 4)
    mov rax, r13
    imul rax, rdi         # rax = i * m
.Lq_inner_vec:
    # Check if we have at least 4 elements left
    mov rcx, rdi
    sub rcx, r14
    cmp rcx, 4
    jl .Lq_inner_tail

    # Load 4 doubles from A[i*m + j : i*m + j + 3]
    mov rax, r13
    imul rax, rdi
    add rax, r14
    movdqu xmm1, [rdx + rax*8]

    # Load 4 doubles from p[j : j + 3]
    movdqu xmm2, [r9 + r14*8]

    # Multiply
    mulpd xmm3, xmm1
    mulpd xmm3, xmm2

    # Horizontal sum: add all 4 elements of xmm3 into xmm0
    # xmm3: [a, b, c, d]
    movapd xmm4, xmm3
    movhlps xmm4, xmm4        # xmm4 = [c, d, c, d]
    addpd xmm3, xmm4           # xmm3 = [a+c, b+d, c+c, d+d]
    movhps xmm4, xmm3, xmm3    # xmm4 = [b+d, b+d, b+d, b+d]  -- wait, let me think
    # Actually: after addpd: xmm3 = [a+c, b+d, c+c, d+d]
    # We want [a+c, b+d, c+c, d+d] -> sum of first two + sum of last two
    # Let's do:
    # movapd xmm4, xmm3
    # shufpd xmm4, xmm4, 1    # swap pairs: [b+d, a+c, d+d, c+c]
    # addpd xmm3, xmm4         # [a+c+b+d, a+c+b+d, c+c+d+d, c+c+d+d]
    # Then extract low double

    # Redo horizontal sum:
    movapd xmm4, xmm3
    # xmm3 = [x0, x1, x2, x3]
    # We want x0+x1+x2+x3
    # Step 1: add adjacent pairs
    shufpd xmm4, xmm4, 1      # xmm4 = [x1, x0, x3, x2]
    addpd xmm3, xmm4           # xmm3 = [x0+x1, x1+x0, x2+x3, x3+x2]
    # Now xmm3 = [S1, S1, S2, S2] where S1=x0+x1, S2=x2+x3
    # Add the two sums
    movhlps xmm4, xmm3         # xmm4 = [x2+x3, x3+x2, x2+x3, x3+x2]  -- no
    # Let's use: extract low and high doubles
    # Actually simpler:
    # After addpd: xmm3 = [x0+x1, x0+x1, x2+x3, x2+x3]  -- wait, no
    # shufpd with imm=1 swaps within each pair of doubles:
    # Original: [x0, x1, x2, x3]
    # shufpd xmm4, xmm4, 1: [x1, x0, x3, x2]
    # addpd: [x0+x1, x1+x0, x2+x3, x3+x2] = [S1, S1, S2, S2]
    # Now we need S1 + S2
    # movhlps xmm4, xmm3 gives [x2+x3, x3+x2, x2+x3, x3+x2] -- not quite
    # Let's do:
    # movapd xmm4, xmm3
    # unpckhpd xmm4, xmm4    -- no

    # Simpler approach: just extract the two low doubles and add
    movapd xmm4, xmm3
    # xmm3 = [S1, S1, S2, S2]
    # We want S1 + S2
    # Extract low double of xmm3: S1
    # Extract high double of xmm3: S2
    # Add them

    # Use movlpd/movhpd to get scalar values
    # Actually, let's use:
    # movsd xmm4, xmm3[0] -- not directly possible
    # Let's use:
    # movlpd to get low, but we need scalar

    # Alternative: use a different horizontal sum
    # mulpd xmm3, xmm1; mulpd xmm3, xmm2
    # Then:
    #   movapd xmm4, xmm3
    #   shufpd xmm4, xmm4, 0x1
    #   addpd xmm3, xmm4
    #   Now xmm3 = [x0+x1, x0+x1, x2+x3, x2+x3]
    #   movhlps xmm4, xmm3   # xmm4 = [x2+x3, x2+x3, x2+x3, x2+x3]
    #   addpd xmm3, xmm4     # xmm3 = [x0+x1+x2+x3, ...]
    #   Then extract low double and add to xmm0

    # Let me redo this properly in the code below

    # For now, let me just do scalar inner loop to avoid errors

.Lq_inner_scalar:
    cmp r14, rdi
    jge .Lq_inner_done

    # offset = i*m + j
    mov rax, r13
    imul rax, rdi
    add rax, r14

    # Load A[i*m+j]
    movsd xmm1, [rdx + rax*8]

    # Load p[j]
    movsd xmm2, [r9 + r14*8]

    # Multiply and add to accumulator
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc r14
    jmp .Lq_inner_scalar
.Lq_inner_done:

    # Store q[i]
    movsd [r8 + r13*8], xmm0

    inc r13
    jmp .Lq_outer
.Lq_outer_done:

    # Pass 2: compute s = A^T * r
    # s[j] = sum_i A[i*m+j] * r[i] for j=0..m-1

    mov r13, 0            # j
.Ls_outer:
    cmp r13, rdi          # compare j with m
    jge .Ls_outer_done

    # Initialize accumulator for s[j] (scalar)
    xorps xmm0, xmm0

    # Inner loop over i
    mov r14, 0            # i
.Ls_inner_scalar:
    cmp r14, rsi
    jge .Ls_inner_done

    # offset = i*m + j
    mov rax, r14
    imul rax, rdi
    add rax, r13

    # Load A[i*m+j]
    movsd xmm1, [rdx + rax*8]

    # Load r[i]
    movsd xmm2, [r12 + r14*8]

    # Multiply and add to accumulator
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc r14
    jmp .Ls_inner_scalar
.Ls_inner_done:

    # Store s[j]
    movsd [rcx + r13*8], xmm0

    inc r13
    jmp .Ls_outer
.Ls_outer_done:

    # Epilogue
    leave
    ret

.size bicg, .-bicg
