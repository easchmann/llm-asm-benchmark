    .section .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    cmpq $0, %rdi
    jle .Lend
    cmpq $3, %rsi
    jl .Lend

    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = tsteps counter
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A base
    movq %rcx, %r15          # r15 = B base

    # stride = n * 8
    movq %r13, %rbx
    shlq $3, %rbx            # rbx = n*8

    # interior = n - 2
    movq %r13, %rax
    subq $2, %rax            # rax = n-2 (interior size)

    # Load 0.2
    movsd .LC0(%rip), %xmm0

.Ltstep:
    # Pass 1: B from A
    movl $1, %r11d            # i = 1
    cmpq %rax, %r11
    jge .Lpass1_done

.Lpass1_i:
    # Row i in A: &A[i][0]
    movq %r11, %rdi
    imulq %r13, %rdi         # i*n
    shlq $3, %rdi            # i*n*8
    leaq (%r14,%rdi), %rsi   # rsi = &A[i][0]

    movl $1, %r10d            # j = 1
    cmpq %rax, %r10
    jge .Lpass1_next_i

.Lpass1_j:
    # Offsets for j
    movq %r10, %r8
    shlq $3, %r8             # r8 = j*8

    # A[i][j] = rsi + r8
    leaq (%rsi,%r8), %r9
    movsd (%r9), %xmm1        # A[i][j]
    movsd -8(%r9), %xmm2     # A[i][j-1]
    addsd %xmm2, %xmm1
    movsd 8(%r9), %xmm2     # A[i][j+1]
    addsd %xmm2, %xmm1

    # A[i+1][j] = rsi + rbx + r8
    leaq (%rsi,%rbx,%r8), %r9
    movsd (%r9), %xmm2
    addsd %xmm2, %xmm1

    # A[i-1][j] = rsi - rbx + r8
    leaq (%rsi,%r8), %r9
    subq %rbx, %r9
    movsd (%r9), %xmm2
    addsd %xmm2, %xmm1

    mulsd %xmm1, %xmm0      # 0.2 * sum

    # Store B[i][j]
    # B[i][j] = r15 + i*n*8 + j*8
    # Compute i*n*8
    movq %r11, %rdi
    imulq %r13, %rdi
    shlq $3, %rdi            # rdi = i*n*8
    # Add j*8 (which is r8)
    addq %r8, %rdi           # rdi = i*n*8 + j*8
    leaq (%r15,%rdi), %rdi   # rdi = &B[i][j]
    movsd %xmm0, (%rdi)

    incq %r10
    cmpq %rax, %r10
    jle .Lpass1_j

.Lpass1_next_i:
    incq %r11
    cmpq %rax, %r11
    jle .Lpass1_i

.Lpass1_done:
    # Pass 2: A from B
    movl $1, %r11d
    cmpq %rax, %r11
    jge .Lpass2_done

.Lpass2_i:
    movq %r11, %rdi
    imulq %r13, %rdi
    shlq $3, %rdi
    leaq (%r15,%rdi), %rsi   # rsi = &B[i][0]

    movl $1, %r10d
    cmpq %rax, %r10
    jge .Lpass2_next_i

.Lpass2_j:
    movq %r10, %r8
    shlq $3, %r8

    leaq (%rsi,%r8), %r9
    movsd (%r9), %xmm1
    movsd -8(%r9), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%r9), %xmm2
    addsd %xmm2, %xmm1

    leaq (%rsi,%rbx,%r8), %r9
    movsd (%r9), %xmm2
    addsd %xmm2, %xmm1

    leaq (%rsi,%r8), %r9
    subq %rbx, %r9
    movsd (%r9), %xmm2
    addsd %xmm2, %xmm1

    mulsd %xmm1, %xmm0

    # Store A[i][j]
    # A[i][j] = r14 + i*n*8 + j*8
    movq %r11, %rdi
    imulq %r13, %rdi
    shlq $3, %rdi            # rdi = i*n*8
    addq %r8, %rdi           # rdi = i*n*8 + j*8
    leaq (%r14,%rdi), %rdi   # rdi = &A[i][j]
    movsd %xmm0, (%rdi)

    incq %r10
    cmpq %rax, %r10
    jle .Lpass2_j

.Lpass2_next_i:
    incq %r11
    cmpq %rax, %r11
    jle .Lpass2_i

.Lpass2_done:
    decq %r12
    jne .Ltstep

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.LC0:
    .double 0.2
