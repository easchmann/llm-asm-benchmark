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

    # Save callee-saved registers we will clobber
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp

    # Load r pointer from stack
    mov r12, [rbp+8]      # r vector

    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # r12 = r

    # We'll compute:
    # q = A * p: q[i] = sum_j A[i*m+j] * p[j], for i in 0..n-1
    # s = A^T * r: s[j] = sum_i A[i*m+j] * r[i], for j in 0..m-1

    # Let's use loops.
    # For q: outer loop over i (rows of A), inner loop over j (columns)
    # For s: outer loop over j (columns), inner loop over i (rows)
    # Or we can do both in a single nested loop: for each i,j, accumulate.

    # Strategy: 
    # For each row i of A:
    #   For each column j:
    #     q[i] += A[i*m+j] * p[j]
    #     s[j] += A[i*m+j] * r[i]

    # But we need to initialize q and s to zero.
    # Since s and q are output only and initial contents undefined, we must zero them first.

    # Zero s: m doubles
    # Zero q: n doubles

    # Let's zero them using loops.
    mov rax, rcx          # rax = s
    mov r13, rdi          # r13 = m
    # Zero m doubles in s
    xorps xmm0, xmm0
    mov rdx, 0
    .Lzero_s_loop:
    cmp rdx, r13
    jge .Lzero_s_done
    # Load 8 doubles at a time if possible
    movaps [rax+rdx*8], xmm0
    add rdx, 1
    jmp .Lzero_s_loop
    .Lzero_s_done:

    # Zero q: n doubles
    mov rax, r8           # rax = q
    mov r13, rsi          # r13 = n
    xorps xmm0, xmm0
    mov rdx, 0
    .Lzero_q_loop:
    cmp rdx, r13
    jge .Lzero_q_done
    movaps [rax+rdx*8], xmm0
    add rdx, 1
    jmp .Lzero_q_loop
    .Lzero_q_done:

    # Now main computation
    # Outer loop: i from 0 to n-1
    # Inner loop: j from 0 to m-1

    mov r14, rsi          # r14 = n (outer loop bound)
    mov r15, rdi          # r15 = m (inner loop bound)

    # We need to keep track of:
    # A base: rdx
    # p: r9
    # r: r12
    # s: rcx
    # q: r8

    # Let's use registers:
    # For inner loop accumulation, we can use xmm registers.
    # For each i:
    #   load r[i] into a register (say xmm5)
    #   for each j:
    #     load A[i*m+j] into xmm0
    #     load p[j] into xmm1
    #     multiply xmm0 * xmm1, add to q[i]
    #     multiply xmm0 * xmm5 (r[i]), add to s[j]

    # But this is scalar. Let's think about vectorization.

    # Since m and n are runtime, let's do simple scalar loops with SSE.

    # Actually, let's restructure:
    # For q[i] = dot product of row i of A with p
    # For s[j] = dot product of column j of A with r

    # Let's compute q first:
    # for i = 0 to n-1:
    #   acc = 0
    #   for j = 0 to m-1:
    #     acc += A[i*m+j] * p[j]
    #   q[i] = acc

    # Then compute s:
    # for j = 0 to m-1:
    #   acc = 0
    #   for i = 0 to n-1:
    #     acc += A[i*m+j] * r[i]
    #   s[j] = acc

    # But this reads A twice. We could combine but it's more complex.
    # Let's do two passes for simplicity.

    # Pass 1: compute q = A * p
    # i loop
    mov r13, 0            # i
    .Lq_outer:
    cmp r13, r14          # compare i with n
    jge .Lq_outer_done

    # Initialize accumulator for q[i]
    xorps xmm0, xmm0      # acc = 0

    # j loop
    mov r15, 0            # j
    .Lq_inner:
    cmp r15, rdi          # compare j with m
    jge .Lq_inner_done

    # offset = i*m + j
    mov rax, r13
    imul rax, rdi         # rax = i * m
    add rax, r15          # rax = i*m + j

    # Load A[i*m+j]
    movsd xmm1, [rdx+rax*8]

    # Load p[j]
    movsd xmm2, [r9+r15*8]

    # Multiply and add
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc r15
    jmp .Lq_inner
    .Lq_inner_done:

    # Store q[i]
    movsd [r8+r13*8], xmm0

    inc r13
    jmp .Lq_outer
    .Lq_outer_done:

    # Pass 2: compute s = A^T * r
    # for j = 0 to m-1:
    #   acc = 0
    #   for i = 0 to n-1:
    #     acc += A[i*m+j] * r[i]
    #   s[j] = acc

    mov r13, 0            # j
    .Ls_outer:
    cmp r13, rdi          # compare j with m
    jge .Ls_outer_done

    # Initialize accumulator for s[j]
    xorps xmm0, xmm0      # acc = 0

    # i loop
    mov r15, 0            # i
    .Ls_inner:
    cmp r15, rsi          # compare i with n
    jge .Ls_inner_done

    # offset = i*m + j
    mov rax, r15
    imul rax, rdi         # rax = i * m
    add rax, r13          # rax = i*m + j

    # Load A[i*m+j]
    movsd xmm1, [rdx+rax*8]

    # Load r[i]
    movsd xmm2, [r12+r15*8]

    # Multiply and add
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc r15
    jmp .Ls_inner
    .Ls_inner_done:

    # Store s[j]
    movsd [rcx+r13*8], xmm0

    inc r13
    jmp .Ls_outer
    .Ls_outer_done:

    # Epilogue
    leave
    ret

.size bicg, .-bicg
