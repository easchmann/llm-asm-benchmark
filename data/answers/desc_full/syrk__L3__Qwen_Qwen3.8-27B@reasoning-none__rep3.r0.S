# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes: C = beta*C + alpha*A*A^T (lower triangle only, including diagonal)
# C is n x n, A is n x m, both row-major.
# Only elements (i,j) with j <= i are updated.
#
# System V ABI:
#   rdi = n
#   rsi = m
#   rdx = alpha
#   rcx = beta
#   r8  = C
#   r9  = A

    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # Align stack to 32 bytes
    and $-32, %rsp

    # Load arguments
    mov %rdi, %rbx       # rbx = n
    mov %rsi, %r12       # r12 = m
    movsd %rdx, %xmm0    # xmm0 = alpha
    movsd %rcx, %xmm1    # xmm1 = beta
    mov %r8, %r13        # r13 = C
    mov %r9, %r14        # r14 = A

    # If m == 0, nothing to do (but problem says m >= 1)
    # If n == 0, nothing to do (but problem says n >= 1)

    # We'll compute for each (i, j) with j <= i:
    # C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
    #
    # Strategy: For each column j (0 to n-1), for each row i (j to n-1):
    #   Compute dot product of A[i][0..m-1] and A[j][0..m-1]
    #   C[i][j] = beta*C[i][j] + alpha * dot
    #
    # We can vectorize over m using SSE2/AVX.

    # Let's use a different approach for better vectorization:
    # For each pair (i, j) with j <= i, compute the dot product.
    # 
    # Actually, let's iterate over i (rows of C), and for each i, iterate over j=0..i.
    # For each (i,j), we compute the dot product of row i and row j of A.
    #
    # To vectorize, we can process multiple k values at once.

    # Let's use the approach:
    # For i = 0 to n-1:
    #   For j = 0 to i:
    #     dot = 0
    #     For k = 0 to m-1:
    #       dot += A[i*m + k] * A[j*m + k]
    #     C[i*n + j] = beta * C[i*n + j] + alpha * dot

    # We'll vectorize the k-loop using SSE2 (2 doubles at a time).

    # Check if n is 0
    cmp $0, %rbx
    je .Ldone

    # Main loop
    # i loop: i = 0, 1, ..., n-1
    xor %r15, %r15       # i = 0 (r15 = i)

.Louter:
    # i is in r15
    # j loop: j = 0, 1, ..., i
    xor %r12, %r12       # j = 0 (we'll use r12 for j, but r12 was m; let me reassign)

    # Let me reorganize register usage:
    # rbx = n, r12 = m, r13 = C, r14 = A
    # We need: i, j, k
    # Let's use: r15 = i, rbp = j, r11 = k (r11 is caller-saved, ok since we don't need to preserve)

    # Actually, let me redo this more carefully.

    # Clear upper registers for SSE use
    # We'll compute dot products using SSE2.

    # For current i (in r15), loop j from 0 to i
    xor %ebp, %ebp       # j = 0

.Lmid:
    # j is in ebp (lower 32 bits), compare with i (r15)
    cmp %ebp, %r15
    je .Lmid_body
    ja .Lmid_body        # j <= i means r15 >= ebp
    # Actually: j goes from 0 to i, so ebp <= r15
    # If ebp > r15, exit
    jg .Lmid_done

.Lmid_body:
    # Compute dot product of A[i][*] and A[j][*]
    # A[i][k] is at r14 + i*m + k
    # A[j][k] is at r14 + j*m + k

    # Load pointers
    mov %rbx, %rax
    imul %r12, %rax      # rax = i * m (r15 * r12)
    # Wait, rax = r15 * r12
    mov %r15, %rax
    imul %r12, %rax      # rax = i * m
    lea (%r14,%rax), %rax   # rax = &A[i][0]

    mov %rbx, %rdx
    imul %r12, %rdx      # rdx = j * m (ebp * r12)
    mov %ebp, %edx
    imul %r12d, %edx     # edx = j * m
    lea (%r14,%rdx), %rdx   # rdx = &A[j][0]

    # Now compute dot product using SSE2
    # xmm0 = alpha, xmm1 = beta (still saved? Let me check - yes, they're in xmm0 and xmm1)
    # Actually, I overwrote them? No, I only used push/pop for general registers.
    # xmm0 and xmm1 still hold alpha and beta.

    # Initialize sum
    xorpd %xmm2, %xmm2

    # k loop: k = 0 to m-1, step 2
    xor %r11, %r11       # k = 0

.Linner:
    cmp %r12, %r11
    jge .Linner_done

    # Load A[i][k] and A[i][k+1]
    movapd (%rax,%r11,8), %xmm3
    # Load A[j][k] and A[j][k+1]
    movapd (%rdx,%r11,8), %xmm4

    # Multiply
    mulpd %xmm4, %xmm3
    # Add to sum
    addpd %xmm3, %xmm2

    add $2, %r11
    jmp .Linner

.Linner_done:
    # Check if m is odd
    test $1, %r12
    jz .Linner_even

    # Handle last element
    mov %r12, %r11       # k = m
    dec %r11              # k = m-1
    movsd (%rax,%r11,8), %xmm3
    movsd (%rdx,%r11,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

.Linner_even:
    # Now xmm2 = dot product (both elements)
    # We need to sum the two doubles in xmm2
    # movlhps to get the low+high, or use shuffle

    # Add the two halves of xmm2
    shufpd $1, %xmm2, %xmm3
    addpd %xmm2, %xmm3   # xmm3 = dot product (scalar, duplicated in both halves)

    # Now C[i*n + j] = beta * C[i*n + j] + alpha * dot
    # C[i*n + j] is at r13 + i*n + j
    mov %r15, %rax
    imul %rbx, %rax      # rax = i * n
    add %ebp, %eax       # eax = i*n + j (lower 32 bits, but let's do 64-bit)
    # Actually need 64-bit
    mov %r15, %rax
    imul %rbx, %rax      # rax = i * n
    add %rbx, %rax       # Wait, ebp is 32-bit
    movzwl %ebp, %r10    # r10 = j
    add %r10, %rax       # rax = i*n + j
    lea (%r13,%rax,8), %rax   # rax = &C[i][j]

    # Load C[i][j]
    movsd (%rax), %xmm4

    # xmm4 = beta * C[i][j]
    mulsd %xmm1, %xmm4   # xmm1 = beta

    # xmm4 = beta * C[i][j] + alpha * dot
    # dot is in xmm3 (scalar duplicated)
    # We want to add alpha * dot to xmm4
    # Use the low double of xmm3
    movsd %xmm3, %xmm5   # Actually, let's just do it directly
    # Multiply dot by alpha
    mulsd %xmm0, %xmm3   # xmm3 = alpha * dot (xmm0 = alpha)
    addsd %xmm3, %xmm4   # xmm4 = beta*C + alpha*dot

    # Store
    movsd %xmm4, (%rax)

    # Next j
    inc %ebp
    jmp .Lmid

.Lmid_done:
    # Next i
    inc %r15
    cmp %rbx, %r15
    jl .Louter

.Ldone:
    and $-32, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk
