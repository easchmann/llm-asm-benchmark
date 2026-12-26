    .text
    .globl syrk
    .type syrk, @function

    # System V x86-64 calling convention:
    #   rdi = n
    #   rsi = m
    #   rdx = alpha (double in XMM, but passed in rdx? No, doubles are in XMM)
    #   Actually, for doubles:
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   r8  = A

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    #
    # System V x86-64 calling convention for this signature:
    #   rdi  = n
    #   rsi  = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx  = C
    #   r8   = A

    # Save callee-saved registers
    push rbp
    push r12
    push r13
    push r14
    push r15
    push rbx
    push rax

    # Save xmm registers (xmm0, xmm1 are caller-saved, but we'll use them)
    # We need to save xmm0 and xmm1 since we'll clobber them
    # Actually, we should save alpha and beta somewhere safe.
    # Let's save alpha in xmm2 and beta in xmm3, or just use them carefully.
    # Better: save them to stack or in callee-saved xmm (none in x86-64 System V for xmm,
    # but we can use the fact that we control our usage).
    # Let's save alpha in xmm2 and beta in xmm3 to keep them available.

    # Store alpha and beta
    movsd xmm2, xmm0   # xmm2 = alpha
    movsd xmm3, xmm1   # xmm3 = beta

    # Set up pointers and counters
    mov r12, rdi      # r12 = n
    mov r13, rsi      # r13 = m
    mov r14, rdx      # r14 = C
    mov r15, r8       # r15 = A

    # We'll use:
    # r10 = i (outer loop counter, 0 to n-1)
    # r11 = j (inner loop counter, 0 to i)
    # rax, rbx, rcx, rdx, rsi, rdi, r8, r9 for temporary use

    # Outer loop: i from 0 to n-1
    xor r10, r10       # i = 0

    .Louter_loop:
    cmp r10, r12
    jge .Ldone

    # i = r10
    # Inner loop: j from 0 to i
    xor r11, r11       # j = 0

    # Precompute base offset for A[i] row: A + i * m * 8
    mov rax, r10
    imul rax, r13      # rax = i * m
    shl rax, 3         # rax = i * m * 8
    lea rax, [r15 + rax]  # rax = pointer to A[i][0]

    .Linner_loop:
    cmp r11, r10
    jg .Linner_done

    # j = r11
    # Compute pointer to A[j][0]: A + j * m * 8
    mov rbx, r11
    imul rbx, r13      # rbx = j * m
    shl rbx, 3         # rbx = j * m * 8
    lea rbx, [r15 + rbx]  # rbx = pointer to A[j][0]

    # Compute dot product of A[i,:] and A[j,:]
    # dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]

    # Initialize accumulator
    xorps xmm0, xmm0   # xmm0 = 0.0

    # We'll process in chunks of 4 doubles using SSE2 (128-bit = 2 doubles, so 4 = 2 iterations)
    # Actually, SSE2 is 128 bits = 2 doubles. Let's process 2 at a time.
    # m = r13

    # Pointers for dot product
    mov r8, rax        # r8 = pointer to A[i][k]
    mov r9, rbx        # r9 = pointer to A[j][k]

    # Process m elements
    # We'll do a loop for m/2 pairs, then handle remainder if odd
    mov rcx, r13       # rcx = m
    shr rcx, 1         # rcx = m / 2 (number of pairs)

    .Ldot_pairs:
    test rcx, rcx
    jbe .Ldot_remainder

    # Load two doubles from A[i]
    movsd xmm1, [r8]
    movsd xmm4, [r8 + 8]

    # Load two doubles from A[j]
    movsd xmm5, [r9]
    movsd xmm6, [r9 + 8]

    # Multiply and accumulate
    mulsd xmm1, xmm5
    mulsd xmm4, xmm6
    addsd xmm0, xmm1
    addsd xmm0, xmm4

    # Advance pointers
    add r8, 16
    add r9, 16
    dec rcx
    jmp .Ldot_pairs

    .Ldot_remainder:
    # Check if m was odd
    test r13, 1
    jz .Ldot_done

    # Handle the last element
    movsd xmm1, [r8]
    movsd xmm5, [r9]
    mulsd xmm1, xmm5
    addsd xmm0, xmm1

    .Ldot_done:
    # xmm0 = dot product

    # Now compute: C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at C + i * n * 8 + j * 8

    # Compute C[i][j] address
    mov r8, r10
    imul r8, r12       # r8 = i * n
    shl r8, 3          # r8 = i * n * 8
    mov rcx, r11
    shl rcx, 3         # rcx = j * 8
    lea r8, [r14 + r8 + rcx]  # r8 = &C[i][j]

    # Load C[i][j]
    movsd xmm1, [r8]

    # Multiply by beta
    mulsd xmm1, xmm3   # xmm1 = beta * C[i][j]

    # Multiply dot by alpha
    mulsd xmm0, xmm2   # xmm0 = alpha * dot

    # Add
    addsd xmm1, xmm0   # xmm1 = beta * C[i][j] + alpha * dot

    # Store back
    movsd [r8], xmm1

    # Next j
    inc r11
    jmp .Linner_loop

    .Linner_done:
    # Next i
    inc r10
    jmp .Louter_loop

    .Ldone:
    # Restore registers
    pop rax
    pop rbx
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret

    .size syrk, .-syrk
