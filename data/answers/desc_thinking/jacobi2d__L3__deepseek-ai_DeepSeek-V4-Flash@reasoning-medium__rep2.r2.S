.globl jacobi2d
.type jacobi2d,@function

.section .text
.p2align 4

jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    movq %r13, %rbx
    shlq $3, %rbx            # row_stride = n * 8 bytes

    leaq -1(%r13), %r11      # n-1, loop bound for i and j

    movsd .Ldouble_0p2(%rip), %xmm5

    xorq %r8, %r8            # t = 0
    jmp .Ltest_t

.Lloop_t:
    # Phase 1: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    movq $1, %r9             # i = 1
    jmp .Ltest_i_1

.Lloop_i_1:
    movq %r9, %rax
    imulq %rbx, %rax         # rax = i * row_stride

    movq %rax, %rcx
    subq %rbx, %rcx          # rcx = (i-1) * row_stride

    movq %rax, %rdx
    addq %rbx, %rdx          # rdx = (i+1) * row_stride

    addq %r14, %rax          # rax = &A[i][0]
    addq %r14, %rcx          # rcx = &A[i-1][0]
    addq %r14, %rdx          # rdx = &A[i+1][0]

    movq %r9, %rsi
    imulq %rbx, %rsi
    addq %r15, %rsi          # rsi = &B[i][0]

    movq $1, %r10            # j = 1
    jmp .Ltest_j_1

.Lloop_j_1:
    movq %r10, %rdi
    shlq $3, %rdi            # rdi = j * 8 bytes

    movsd (%rax,%rdi), %xmm0 # A[i][j]
    movsd -8(%rax,%rdi), %xmm1
    movsd 8(%rax,%rdi), %xmm2
    movsd (%rcx,%rdi), %xmm3
    movsd (%rdx,%rdi), %xmm4

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rsi,%rdi)

    incq %r10
.Ltest_j_1:
    cmpq %r11, %r10
    jl .Lloop_j_1

    incq %r9
.Ltest_i_1:
    cmpq %r11, %r9
    jl .Lloop_i_1

    # Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
    movq $1, %r9             # i = 1
    jmp .Ltest_i_2

.Lloop_i_2:
    movq %r9, %rax
    imulq %rbx, %rax

    movq %rax, %rcx
    subq %rbx, %rcx

    movq %rax, %rdx
    addq %rbx, %rdx

    addq %r15, %rax          # rax = &B[i][0]
    addq %r15, %rcx          # rcx = &B[i-1][0]
    addq %r15, %rdx          # rdx = &B[i+1][0]

    movq %r9, %rsi
    imulq %rbx, %rsi
    addq %r14, %rsi          # rsi = &A[i][0]

    movq $1, %r10            # j = 1
    jmp .Ltest_j_2

.Lloop_j_2:
    movq %r10, %rdi
    shlq $3, %rdi

    movsd (%rax,%rdi), %xmm0 # B[i][j]
    movsd -8(%rax,%rdi), %xmm1
    movsd 8(%rax,%rdi), %xmm2
    movsd (%rcx,%rdi), %xmm3
    movsd (%rdx,%rdi), %xmm4

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rsi,%rdi)

    incq %r10
.Ltest_j_2:
    cmpq %r11, %r10
    jl .Lloop_j_2

    incq %r9
.Ltest_i_2:
    cmpq %r11, %r9
    jl .Lloop_i_2

    incq %r8
.Ltest_t:
    cmpq %r12, %r8
    jl .Lloop_t

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d

.section .rodata
.p2align 3
.Ldouble_0p2:
    .double 0.2

.section .note.GNU-stack,"",@progbits
