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
#   rdx = alpha (in xmm0)
#   rcx = beta (in xmm1)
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
    # rdx contains alpha as double in xmm0 (System V passes double in xmm0)
    # rcx contains beta as double in xmm1 (System V passes double in xmm1)
    # But wait - System V passes doubles in xmm registers for the first 8 args
    # Args: rdi(n), rsi(m), xmm0(alpha), xmm1(beta), r8(C), r9(A)
    # So alpha is already in xmm0, beta in xmm1
    # Let's save them to xmm registers we'll use
    movsd %xmm0, %xmm3   # xmm3 = alpha
    movsd %xmm1, %xmm4   # xmm4 = beta
    mov %r8, %r13        # r13 = C
    mov %r9, %r14        # r14 = A

    # If n is 0, nothing to do
    cmp $0, %rbx
    je .Ldone

    # Main loop
    # i loop: i = 0, 1, ..., n-1
    xor %r15, %r15       # i = 0 (r15 = i)

.Louter:
    # i is in r15
    # j loop: j = 0, 1, ..., i
    xor %r11, %r11       # j = 0 (r11 = j)

.Lmid:
    # j is in r11, compare with i (r15)
    cmp %r15, %r11
    jg .Lmid_done        # if j > i, exit

    # Compute dot product of A[i][*] and A[j][*]
    # A[i][k] is at r14 + i*m + k
    # A[j][k] is at r14 + j*m + k

    # Load pointers
    mov %r15, %rax
    imul %r12, %rax      # rax = i * m
    lea (%r14,%rax), %rax   # rax = &A[i][0]

    mov %r11, %rdx
    imul %r12, %rdx      # rdx = j * m
    lea (%r14,%rdx), %rdx   # rdx = &A[j][0]

    # Now compute dot product using SSE2
    # xmm3 = alpha, xmm4 = beta

    # Initialize sum
    xorpd %xmm0, %xmm0

    # k loop: k = 0 to m-1, step 2
    xor %r10, %r10       # k = 0

.Linner:
    cmp %r12, %r10
    jge .Linner_done

    # Load A[i][k] and A[i][k+1]
    movapd (%rax,%r10,8), %xmm1
    # Load A[j][k] and A[j][k+1]
    movapd (%rdx,%r10,8), %xmm2

    # Multiply
    mulpd %xmm2, %xmm1
    # Add to sum
    addpd %xmm1, %xmm0

    add $2, %r10
    jmp .Linner

.Linner_done:
    # Check if m is odd
    test $1, %r12
    jz .Linner_even

    # Handle last element
    mov %r12, %r10       # k = m
    dec %r10              # k = m-1
    movsd (%rax,%r10,8), %xmm1
    movsd (%rdx,%r10,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.Linner_even:
    # Now xmm0 = dot product (both elements if m >= 2, or single if m=1)
    # We need to sum the two doubles in xmm0
    shufpd $1, %xmm0, %xmm1
    addpd %xmm0, %xmm1   # xmm1 = dot product (scalar, duplicated in both halves)

    # Now C[i*n + j] = beta * C[i*n + j] + alpha * dot
    # C[i*n + j] is at r13 + i*n + j
    mov %r15, %rax
    imul %rbx, %rax      # rax = i * n
    add %r11, %rax       # rax = i*n + j
    lea (%r13,%rax,8), %rax   # rax = &C[i][j]

    # Load C[i][j]
    movsd (%rax), %xmm2

    # xmm2 = beta * C[i][j]
    mulsd %xmm4, %xmm2   # xmm4 = beta

    # xmm2 = beta * C[i][j] + alpha * dot
    # dot is in xmm1 (scalar duplicated)
    # Multiply dot by alpha
    mulsd %xmm3, %xmm1   # xmm1 = alpha * dot (xmm3 = alpha)
    addsd %xmm1, %xmm2   # xmm2 = beta*C + alpha*dot

    # Store
    movsd %xmm2, (%rax)

    # Next j
    inc %r11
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
