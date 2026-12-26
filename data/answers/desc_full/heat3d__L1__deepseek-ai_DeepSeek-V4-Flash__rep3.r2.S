    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp        # align stack

    # constants
    movsd .L125(%rip), %xmm15      # 0.125

    # n-2 for loop limits
    movq %rsi, %r10
    subq $2, %r10            # r10 = n-2 (loop count for i, j)

    # precompute n*n and n*8 (stride in bytes)
    movq %rsi, %r11
    imulq %rsi, %r11         # r11 = n*n
    movq %rsi, %r12
    shlq $3, %r12            # r12 = n*8 (row stride in bytes)

    # Time step loop
    movq %rdi, %r9           # tsteps counter
.Ltloop:
    testq %r9, %r9
    jz .Ldone

    # ========== FIRST SWEEP: B from A ==========
    # for i = 1 .. n-2
    movq $1, %r13            # i loop
.Li1:
    cmpq %r10, %r13
    jg .Lend_i1

    # for j = 1 .. n-2
    movq $1, %r14            # j loop
.Lj1:
    cmpq %r10, %r14
    jg .Lend_j1

    # pointer setup for A[i][j][1]
    # base = (i*n + j)*n + 1
    movq %r13, %rax
    imulq %rsi, %rax         # i*n
    addq %r14, %rax          # i*n + j
    imulq %rsi, %rax         # (i*n+j)*n
    addq $1, %rax            # +1
    leaq (%rdx,%rax,8), %r15 # &A[i][j][1]
    leaq (%rcx,%rax,8), %r16 # &B[i][j][1]

    # pointers for neighbor rows (i-1, i+1) in A
    leaq (%r15,%r12), %r8    # A[i+1][j][1] (added n*8)
    leaq (%r15), %r11        # A[i][j][1]
    subq %r12, %r11          # A[i-1][j][1]

    # pointers for neighbor columns (j-1, j+1) in A
    leaq (%r15,%r12), %rax   # A[i][j+1][1] (added n*8)
    subq %r12, %r15          # A[i][j-1][1] (subtract n*8)
    movq %r15, %r13          # save for later use
    movq %rax, %r14          # save for later use

    # restore A[i][j][1] pointer
    leaq (%r13,%r12), %r15   # A[i][j][1] = A[i][j-1][1] + n*8

    # k loop: k = 1 to n-2
    movq $1, %rbx
.Lk1:
    cmpq %r10, %rbx
    jg .Lend_k1

    # Load A[i][j][k]
    movsd (%r15), %xmm0        # A[i][j][k]
    movsd -8(%r15), %xmm1      # A[i][j][k-1]
    movsd 8(%r15), %xmm2       # A[i][j][k+1]
    movsd (%r11), %xmm3        # A[i-1][j][k]
    movsd (%r8), %xmm4         # A[i+1][j][k]
    movsd (%r13), %xmm5        # A[i][j-1][k]
    movsd (%r14), %xmm6        # A[i][j+1][k]

    # tmp = A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*A[i][j][k]
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8         # A[i][j+1] - 2*A[i][j]
    addsd %xmm5, %xmm8         # + A[i][j-1]

    # tmp2 = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*A[i][j][k]
    movsd %xmm2, %xmm9
    subsd %xmm7, %xmm9         # A[i][j][k+1] - 2*A[i][j][k]
    addsd %xmm1, %xmm9         # + A[i][j][k-1]

    # tmp3 = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7         # 2*A[i][j][k]
    movsd %xmm4, %xmm10
    subsd %xmm7, %xmm10        # A[i+1] - 2*A[i]
    addsd %xmm3, %xmm10        # + A[i-1]

    # sum tmp1+tmp2+tmp3
    addsd %xmm8, %xmm9
    addsd %xmm10, %xmm9

    # B[i][j][k] = A[i][j][k] + 0.125 * sum
    mulsd %xmm15, %xmm9
    addsd %xmm0, %xmm9
    movsd %xmm9, (%r16)

    # advance k pointers
    addq $8, %r15
    addq $8, %r16
    addq $8, %r11
    addq $8, %r8
    addq $8, %r13
    addq $8, %r14
    incq %rbx
    jmp .Lk1

.Lend_k1:
    # next j
    incq %r14
    jmp .Lj1

.Lend_j1:
    # next i
    incq %r13
    jmp .Li1

.Lend_i1:

    # ========== SECOND SWEEP: A from B ==========
    movq $1, %r13            # i loop
.Li2:
    cmpq %r10, %r13
    jg .Lend_i2

    movq $1, %r14            # j loop
.Lj2:
    cmpq %r10, %r14
    jg .Lend_j2

    # pointer setup for B[i][j][1]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r14, %rax
    imulq %rsi, %rax
    addq $1, %rax
    leaq (%rcx,%rax,8), %r15 # &B[i][j][1]
    leaq (%rdx,%rax,8), %r16 # &A[i][j][1]

    # pointers for neighbor rows (i-1, i+1) in B
    leaq (%r15,%r12), %r8    # B[i+1][j][1]
    leaq (%r15), %r11        # B[i][j][1]
    subq %r12, %r11          # B[i-1][j][1]

    # pointers for neighbor columns (j-1, j+1) in B
    leaq (%r15,%r12), %rax   # B[i][j+1][1]
    subq %r12, %r15          # B[i][j-1][1]
    movq %r15, %r13          # save for later
    movq %rax, %r14          # save for later

    # restore B[i][j][1] pointer
    leaq (%r13,%r12), %r15   # B[i][j][1] = B[i][j-1][1] + n*8

    movq $1, %rbx
.Lk2:
    cmpq %r10, %rbx
    jg .Lend_k2

    movsd (%r15), %xmm0        # B[i][j][k]
    movsd -8(%r15), %xmm1      # B[i][j][k-1]
    movsd 8(%r15), %xmm2       # B[i][j][k+1]
    movsd (%r11), %xmm3        # B[i-1][j][k]
    movsd (%r8), %xmm4         # B[i+1][j][k]
    movsd (%r13), %xmm5        # B[i][j-1][k]
    movsd (%r14), %xmm6        # B[i][j+1][k]

    # tmp = B[i][j+1][k] - 2*B[i][j][k] + B[i][j-1][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    addsd %xmm5, %xmm8

    # tmp2 = B[i][j][k+1] - 2*B[i][j][k] + B[i][j][k-1]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm2, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm1, %xmm9

    # tmp3 = B[i+1][j][k] - 2*B[i][j][k] + B[i-1][j][k]
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm4, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm3, %xmm10

    # sum and compute A[i][j][k]
    addsd %xmm8, %xmm9
    addsd %xmm10, %xmm9
    mulsd %xmm15, %xmm9
    addsd %xmm0, %xmm9
    movsd %xmm9, (%r16)

    # advance pointers
    addq $8, %r15
    addq $8, %r16
    addq $8, %r11
    addq $8, %r8
    addq $8, %r13
    addq $8, %r14
    incq %rbx
    jmp .Lk2

.Lend_k2:
    incq %r14
    jmp .Lj2

.Lend_j2:
    incq %r13
    jmp .Li2

.Lend_i2:

    decq %r9
    jmp .Ltloop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.L125:  .double 0.125

    .text
    .size heat3d, .-heat3d
