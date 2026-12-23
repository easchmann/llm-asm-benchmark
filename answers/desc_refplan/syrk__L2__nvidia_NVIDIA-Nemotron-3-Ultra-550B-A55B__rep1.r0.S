.section .text
.globl syrk
.type syrk, @function
syrk:
    pushq   %rbx                    # Save callee-saved rbx

    # Argument setup
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    movq    %rdx, %r9               # r9 = current row of C (starts at C)
    movq    %rcx, %r8               # r8 = current row i of A (starts at A)
    movq    %rsi, %rbx              # rbx = m
    andq    $-4, %rbx               # rbx = m & -4 (vector loop limit)
    xorq    %rdx, %rdx              # rdx = i = 0 (row index)

.outer_loop:
    cmpq    %rdi, %rdx              # Compare i with n
    jge     .outer_end              # If i >= n, exit

    movq    %rcx, %r10              # r10 = row j of A (starts at A for each i)
    xorq    %r11, %r11              # r11 = j = 0

.inner_loop:
    cmpq    %rdx, %r11              # Compare j with i
    jg      .inner_end              # If j > i, exit inner loop (lower triangle only)

    # Dot product of A[i] and A[j] into xmm2 (scalar) / ymm2 (vector)
    vxorpd  %ymm2, %ymm2, %ymm2     # Zero vector accumulator
    xorq    %rax, %rax              # rax = k = 0

.vector_loop:
    cmpq    %rbx, %rax              # Compare k with m_vec
    jge     .vector_end             # If k >= m_vec, exit vector loop

    vmovupd (%r8, %rax, 8), %ymm3   # Load 4 doubles from A[i][k]
    vmovupd (%r10, %rax, 8), %ymm4  # Load 4 doubles from A[j][k]
    vmulpd  %ymm3, %ymm4, %ymm3     # Multiply pairs
    vaddpd  %ymm3, %ymm2, %ymm2     # Accumulate
    addq    $4, %rax                # k += 4
    jmp     .vector_loop

.vector_end:
    # Horizontal sum of ymm2 -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm3   # High 128 bits to xmm3
    vaddpd  %xmm3, %xmm2, %xmm2     # Add high to low
    vhaddpd %xmm2, %xmm2, %xmm2     # Horizontal add: xmm2[0] = sum of 4 lanes

.scalar_loop:
    cmpq    %rsi, %rax              # Compare k with m
    jge     .scalar_end             # If k >= m, exit scalar loop

    movsd   (%r8, %rax, 8), %xmm3   # Load A[i][k]
    movsd   (%r10, %rax, 8), %xmm4  # Load A[j][k]
    mulsd   %xmm4, %xmm3            # Multiply
    addsd   %xmm3, %xmm2            # Accumulate into scalar (xmm2[0])
    addq    $1, %rax                # k += 1
    jmp     .scalar_loop

.scalar_end:
    # C[i][j] = beta * C[i][j] + alpha * dot
    # r9 points to C[i][0], j in r11
    movsd   (%r9, %r11, 8), %xmm3   # Load C[i][j]
    mulsd   %xmm1, %xmm3            # beta * C[i][j]
    mulsd   %xmm0, %xmm2            # alpha * dot
    addsd   %xmm2, %xmm3            # Sum
    movsd   %xmm3, (%r9, %r11, 8)   # Store back to C[i][j]

    # Next j
    addq    $1, %r11                # j++
    leaq    (%r10, %rsi, 8), %r10   # r10 += m * 8 (next row of A)
    jmp     .inner_loop

.inner_end:
    # Next i
    addq    $1, %rdx                # i++
    leaq    (%r9, %rdi, 8), %r9     # r9 += n * 8 (next row of C)
    leaq    (%r8, %rsi, 8), %r8     # r8 += m * 8 (next row of A)
    jmp     .outer_loop

.outer_end:
    popq    %rbx                    # Restore rbx
    vzeroupper                      # Clean upper YMM state for SSE compatibility
    ret

.size syrk, .-syrk
