    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V x86-64 Linux calling convention:
#   %rdi  = n
#   %rsi  = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx  = C (double*)
#   %rcx  = A (const double*)
#
# C is n x n, lower triangle (including diagonal) is updated:
#   C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]  for j <= i
#
# A is n x m, row-major.

syrk:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Store arguments in callee-saved registers
    mov %rdi, %r12    # r12 = n
    mov %rsi, %r13    # r13 = m
    mov %rdx, %r14    # r14 = C
    mov %rcx, %r15    # r15 = A

    # Save alpha and beta to safe xmm registers
    # xmm2 = alpha, xmm3 = beta
    movsd %xmm0, %xmm2
    movsd %xmm1, %xmm3

    # If n <= 0, nothing to do
    test %r12, %r12
    jle .syrk_done

    # If m == 0, then dot products are 0, so C[i][j] = beta * C[i][j] for j <= i
    # But the problem says m >= 1, so we don't need to handle m == 0 specially,
    # but let's handle it just in case.

    # Outer loop: i = 0 to n-1
    xor %rax, %rax

.syrk_i_loop:
    cmp %r12, %rax    # i < n?
    jge .syrk_done

    # rax = i
    # Compute pointer to A row i: A + i*m
    mov %rax, %rbx
    imul %r13, %rbx      # rbx = i * m
    add %r15, %rbx       # rbx = &A[i][0]
    mov %rbx, %r11       # r11 = ptr to A row i

    # Compute pointer to C row i: C + i*n
    mov %rax, %rdx
    imul %r12, %rdx      # rdx = i * n
    add %r14, %rdx       # rdx = &C[i][0]

    # Inner loop: j = 0 to i
    xor %rsi, %rsi

.syrk_j_loop:
    cmp %rax, %rsi       # j <= i?
    jg .syrk_next_i

    # rsi = j
    # Compute pointer to A row j: A + j*m
    mov %rsi, %rdi
    imul %r13, %rdi      # rdi = j * m
    add %r15, %rdi       # rdi = &A[j][0]

    # Compute dot product of A row i and A row j
    # dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorpd %xmm0, %xmm0   # xmm0 = 0 (accumulator)

    mov %r11, %r8        # r8 = ptr to A row i
    mov %r13, %rcx       # rcx = m (counter)

.syrk_dot_loop:
    test %rcx, %rcx
    je .syrk_dot_done

    # Process one double at a time
    movsd (%r8), %xmm1        # xmm1 = A[i][k]
    movsd (%rdi), %xmm4       # xmm4 = A[j][k]
    mulsd %xmm4, %xmm1        # xmm1 = A[i][k] * A[j][k]
    addsd %xmm1, %xmm0        # dot += A[i][k] * A[j][k]

    add $8, %r8
    add $8, %rdi
    dec %rcx
    jmp .syrk_dot_loop

.syrk_dot_done:
    # xmm0 = dot product
    # Now compute: C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at &C[i][0] + j*8 = rdx + j*8
    # rdx = &C[i][0]
    # j is in rsi

    lea (%rdx, %rsi, 8), %r9   # r9 = &C[i][j]

    movsd (%r9), %xmm1          # xmm1 = C[i][j]
    mulsd %xmm3, %xmm1          # xmm1 = beta * C[i][j]
    mulsd %xmm2, %xmm0          # xmm0 = alpha * dot
    addsd %xmm0, %xmm1          # xmm1 = beta*C[i][j] + alpha*dot
    movsd %xmm1, (%r9)          # store back

    # Next j
    inc %rsi
    jmp .syrk_j_loop

.syrk_next_i:
    inc %rax
    jmp .syrk_i_loop

.syrk_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size syrk, .-syrk
