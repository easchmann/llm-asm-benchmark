# syrk: C = alpha * A * A^T + beta * C on lower triangle (row-major)
# A is n x m, C is n x n
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

.text
.globl syrk
.type syrk, @function

syrk:
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # rcx = A

    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = m
    movq %rdx, %r13      # r13 = C
    movq %rcx, %r14      # r14 = A
    movapd %xmm0, %xmm15 # xmm15 = alpha
    movapd %xmm1, %xmm14 # xmm14 = beta

    # Outer loop: i from 0 to n-1
    # For each i, inner loop j from 0 to i
    # For each (i,j), compute dot product of A[i] and A[j], then update C[i][j]

    xorq %r15, %r15      # r15 = i = 0

.outer_loop:
    # r15 = i
    cmpq %rbx, %r15
    jge .done            # if i >= n, done

    # Compute pointer to A[i]: A + i * m * 8
    movq %r15, %r8
    imulq %r12, %r8
    leaq (%r14,%r8,8), %r8  # r8 = A + i*m*8 (pointer to A[i])

    # Inner loop: j from 0 to i
    xorq %r11, %r11      # r11 = j = 0

.inner_loop:
    # r11 = j
    cmpq %r15, %r11
    jg .inner_done       # if j > i, done with this i

    # Compute pointer to A[j]: A + j * m * 8
    movq %r11, %r9
    imulq %r12, %r9
    leaq (%r14,%r9,8), %r9  # r9 = A + j*m*8 (pointer to A[j])

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # r8 = pointer to A[i]
    # r9 = pointer to A[j]
    # Use xmm2 as accumulator
    xorpd %xmm2, %xmm2   # xmm2 = 0.0

    xorq %rax, %rax      # rax = k = 0

.dot_product:
    cmpq %r12, %rax
    jge .dot_done

    # Load A[i][k] and A[j][k]
    movsd (%r8,%rax,8), %xmm3  # xmm3 = A[i][k]
    movsd (%r9,%rax,8), %xmm4  # xmm4 = A[j][k]

    # Multiply and add to accumulator
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %rax
    jmp .dot_product

.dot_done:
    # xmm2 = dot product = A[i] . A[j]

    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] is at C + i*n*8 + j*8

    # Compute pointer to C[i][j]
    movq %r15, %r10
    imulq %rbx, %r10     # r10 = i * n
    addq %r11, %r10      # r10 = i*n + j
    leaq (%r13,%r10,8), %r10  # r10 = C + (i*n+j)*8

    # Load C[i][j]
    movsd (%r10), %xmm3  # xmm3 = C[i][j]

    # Compute alpha * dot
    mulsd %xmm15, %xmm2  # xmm2 = alpha * dot

    # Compute beta * C[i][j]
    mulsd %xmm14, %xmm3  # xmm3 = beta * C[i][j]

    # Add them
    addsd %xmm3, %xmm2   # xmm2 = alpha*dot + beta*C[i][j]

    # Store back to C[i][j]
    movsd %xmm2, (%r10)

    # Next j
    incq %r11
    jmp .inner_loop

.inner_done:
    # Next i
    incq %r15
    jmp .outer_loop

.done:
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.size syrk, .-syrk
