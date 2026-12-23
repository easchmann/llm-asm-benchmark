.text
.globl heat3d

# heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    leaq -1(%r13), %r8       # n-1  (loop limit)

    # Precompute strides in bytes
    movq %r13, %rax
    shlq $3, %rax
    movq %rax, %r11          # n*8  (j stride)

    movq %r13, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movq %rax, %r9           # n*n*8 (i stride)

    # constants: 0.125 and -2.0
    movsd .Lc125(%rip), %xmm8
    movsd .Lcminus2(%rip), %xmm9

    xorl %ebp, %ebp          # t = 0

.Ltloop:
    cmpq %r12, %rbp
    jge .Ldone

    # ---------------- Phase 1: A -> B ----------------
    movq $1, %rbx            # i = 1
.Li1:
    cmpq %r8, %rbx
    jge .Lphase2

    # Compute base offset for row i
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r14,%rax), %r10   # A + i*n*n*8
    leaq (%r15,%rax), %rdx   # B + i*n*n*8

    movq $1, %rbp            # j = 1
.Lj1:
    cmpq %r8, %rbp
    jge .Lnext_i1

    # Compute row offset for j
    movq %rbp, %rax
    imulq %r11, %rax
    leaq (%r10,%rax), %rsi   # A + (i*n+j)*n*8
    leaq (%rdx,%rax), %rdi   # B + (i*n+j)*n*8

    movq $1, %rcx            # k = 1
.Lk1:
    cmpq %r8, %rcx
    jge .Lnext_j1

    # Compute address for A[i][j][k]
    # rsi points to A + (i*n+j)*n*8, add k for element
    movq %rsi, %rax
    addq %rcx, %rax          # rax = &A[i][j][k]

    movsd (%rax), %xmm0      # center
    movsd -8(%rax), %xmm1    # k-1
    movsd 8(%rax), %xmm2     # k+1

    # i-1 and i+1
    movq %rax, %rbx
    subq %r9, %rbx
    movsd (%rbx), %xmm3      # A[i-1][j][k]
    movq %rax, %rbx
    addq %r9, %rbx
    movsd (%rbx), %xmm4      # A[i+1][j][k]

    # j-1 and j+1
    movq %rax, %rbx
    subq %r11, %rbx
    movsd (%rbx), %xmm5      # A[i][j-1][k]
    movq %rax, %rbx
    addq %r11, %rbx
    movsd (%rbx), %xmm6      # A[i][j+1][k]

    # Compute B[i][j][k] = 0.125*( (A[i+1]+A[i-1]-2*center) +
    #                              (A[j+1]+A[j-1]-2*center) +
    #                              (A[k+1]+A[k-1]-2*center) ) + center
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7       # 2*center

    movsd %xmm3, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm4, %xmm10

    movsd %xmm5, %xmm11
    subsd %xmm7, %xmm11
    addsd %xmm6, %xmm11

    movsd %xmm1, %xmm12
    subsd %xmm7, %xmm12
    addsd %xmm2, %xmm12

    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10
    mulsd %xmm8, %xmm10      # * 0.125
    addsd %xmm0, %xmm10      # + center

    # Store to B[i][j][k]
    movq %rdi, %rax
    addq %rcx, %rax
    movsd %xmm10, (%rax)

    incq %rcx
    jmp .Lk1

.Lnext_j1:
    incq %rbp
    jmp .Lj1

.Lnext_i1:
    incq %rbx
    jmp .Li1

.Lphase2:
    # ---------------- Phase 2: B -> A ----------------
    movq $1, %rbx            # i = 1
.Li2:
    cmpq %r8, %rbx
    jge .Lnext_t

    # Compute base offset for row i
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r14,%rax), %r10   # A + i*n*n*8
    leaq (%r15,%rax), %rdx   # B + i*n*n*8

    movq $1, %rbp            # j = 1
.Lj2:
    cmpq %r8, %rbp
    jge .Lnext_i2

    # Compute row offset for j
    movq %rbp, %rax
    imulq %r11, %rax
    leaq (%r10,%rax), %rsi   # A + (i*n+j)*n*8
    leaq (%rdx,%rax), %rdi   # B + (i*n+j)*n*8

    movq $1, %rcx            # k = 1
.Lk2:
    cmpq %r8, %rcx
    jge .Lnext_j2

    # Compute address for B[i][j][k]
    movq %rdi, %rax
    addq %rcx, %rax          # rax = &B[i][j][k]

    movsd (%rax), %xmm0      # center
    movsd -8(%rax), %xmm1    # k-1
    movsd 8(%rax), %xmm2     # k+1

    # i-1 and i+1
    movq %rax, %rdx
    subq %r9, %rdx
    movsd (%rdx), %xmm3      # B[i-1][j][k]
    movq %rax, %rdx
    addq %r9, %rdx
    movsd (%rdx), %xmm4      # B[i+1][j][k]

    # j-1 and j+1
    movq %rax, %rdx
    subq %r11, %rdx
    movsd (%rdx), %xmm5      # B[i][j-1][k]
    movq %rax, %rdx
    addq %r11, %rdx
    movsd (%rdx), %xmm6      # B[i][j+1][k]

    # Compute A[i][j][k] same formula with B data
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7       # 2*center

    movsd %xmm3, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm4, %xmm10

    movsd %xmm5, %xmm11
    subsd %xmm7, %xmm11
    addsd %xmm6, %xmm11

    movsd %xmm1, %xmm12
    subsd %xmm7, %xmm12
    addsd %xmm2, %xmm12

    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm0, %xmm10

    # Store to A[i][j][k]
    movq %rsi, %rax
    addq %rcx, %rax
    movsd %xmm10, (%rax)

    incq %rcx
    jmp .Lk2

.Lnext_j2:
    incq %rbp
    jmp .Lj2

.Lnext_i2:
    incq %rbx
    jmp .Li2

.Lnext_t:
    incq %rbp
    jmp .Ltloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lc125:    .double 0.125
.Lcminus2: .double -2.0
