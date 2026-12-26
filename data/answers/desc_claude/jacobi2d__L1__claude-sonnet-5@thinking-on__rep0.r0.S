    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12        # r12 = tsteps
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = B

    leaq -2(%r13), %rbx    # rbx = m = n-2  (max index for interior loops)
    movq %r13, %r11
    shlq $3, %r11          # r11 = stride in bytes = n*8

    testq %rbx, %rbx       # if m <= 0 nothing to do (n>=3 guarantees m>=1)
    jle .Ldone

    movsd .Lconst_02(%rip), %xmm2   # xmm2 = 0.2 constant, kept resident

.Ltstep_loop:
    testq %r12, %r12
    jle .Ldone

    # ---------------- Step 1: B[i][j] = f(A) ----------------
    movq $1, %r9                # i = 1
.Li_loop1:
    cmpq %rbx, %r9
    jg .Li_loop1_end

    movq %r9, %r10
    imulq %r11, %r10            # r10 = i*stride (bytes)

    leaq (%r14,%r10), %r8        # r8  = &A[i][0]
    movq %r8, %rdi
    subq %r11, %rdi               # rdi = &A[i-1][0]
    leaq (%r8,%r11), %rsi         # rsi = &A[i+1][0]
    leaq (%r15,%r10), %rcx        # rcx = &B[i][0]

    addq $8, %r8                 # advance all to column 1
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rcx

    movq $1, %r10                # j = 1
.Lj_loop1:
    cmpq %rbx, %r10
    jg .Lj_loop1_end

    movsd (%r8), %xmm0           # A[i][j]
    movsd -8(%r8), %xmm1         # A[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%r8), %xmm1          # A[i][j+1]
    addsd %xmm1, %xmm0
    movsd (%rsi), %xmm1          # A[i+1][j]
    addsd %xmm1, %xmm0
    movsd (%rdi), %xmm1          # A[i-1][j]
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rcx)          # B[i][j]

    addq $8, %r8
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rcx
    incq %r10
    jmp .Lj_loop1
.Lj_loop1_end:

    incq %r9
    jmp .Li_loop1
.Li_loop1_end:

    # ---------------- Step 2: A[i][j] = f(B) ----------------
    movq $1, %r9                 # i = 1
.Li_loop2:
    cmpq %rbx, %r9
    jg .Li_loop2_end

    movq %r9, %r10
    imulq %r11, %r10             # r10 = i*stride (bytes)

    leaq (%r15,%r10), %r8         # r8  = &B[i][0]
    movq %r8, %rdi
    subq %r11, %rdi                # rdi = &B[i-1][0]
    leaq (%r8,%r11), %rsi          # rsi = &B[i+1][0]
    leaq (%r14,%r10), %rcx         # rcx = &A[i][0] (dest)

    addq $8, %r8
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rcx

    movq $1, %r10                 # j = 1
.Lj_loop2:
    cmpq %rbx, %r10
    jg .Lj_loop2_end

    movsd (%r8), %xmm0            # B[i][j]
    movsd -8(%r8), %xmm1          # B[i][j-1]
    addsd %xmm1, %xmm0
    movsd 8(%r8), %xmm1           # B[i][j+1]
    addsd %xmm1, %xmm0
    movsd (%rsi), %xmm1           # B[i+1][j]
    addsd %xmm1, %xmm0
    movsd (%rdi), %xmm1           # B[i-1][j]
    addsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rcx)           # A[i][j]

    addq $8, %r8
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rcx
    incq %r10
    jmp .Lj_loop2
.Lj_loop2_end:

    incq %r9
    jmp .Li_loop2
.Li_loop2_end:

    decq %r12
    jmp .Ltstep_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2
