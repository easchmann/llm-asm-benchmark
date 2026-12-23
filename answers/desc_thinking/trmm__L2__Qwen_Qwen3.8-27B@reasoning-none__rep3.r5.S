    .text
    .globl trmm
    .type trmm, @function
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp       # 16 bytes for alignment (RBP is 16-aligned after push)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha to stack
    movsd   %xmm0, -8(%rbp)

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A pointer
    movq    %rcx, %r15        # B pointer

    # Loop over rows i of B (and columns i of A)
    movq    $0, %rbx          # i = 0

.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone_i

    movq    $0, %r10          # c = 0

.Lc_loop:
    cmpq    %r13, %r10
    jge     .Ldone_c

    # Accumulator for C[i,c] = sum of A[j,i]*B[j,c] for j=i to m-1
    # Start with j=i: A[i,i]=1, so contribution is B[i,c]
    
    # Compute index of B[i,c] = i*n + c
    leaq    (%rbx, %r13, 1), %rax   # i * n
    addq    %r10, %rax              # + c
    addq    %r15, %rax              # + B
    vmovsd  (%rax), %xmm0           # acc = B[i,c]

    # Loop j from i+1 to m-1
    leaq    1(%rbx), %r8            # j = i + 1

.Lj_loop:
    cmpq    %r12, %r8
    jge     .Ldone_j

    # Load A[j,i]: index = j*m + i
    leaq    (%r8, %r12, 1), %rax    # j * m
    addq    %rbx, %rax              # + i
    addq    %r14, %rax              # + A
    vmovsd  (%rax), %xmm1           # A[j,i]

    # Load B[j,c]: index = j*n + c
    leaq    (%r8, %r13, 1), %rax    # j * n
    addq    %r10, %rax              # + c
    addq    %r15, %rax              # + B
    vmovsd  (%rax), %xmm2           # B[j,c]

    # acc += A[j,i] * B[j,c]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r8
    jmp     .Lj_loop

.Ldone_j:
    # Multiply by alpha
    movsd   -8(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    # Store result to B[i,c]
    leaq    (%rbx, %r13, 1), %rax   # i * n
    addq    %r10, %rax              # + c
    addq    %r15, %rax              # + B
    vmovsd  %xmm0, (%rax)

    incq    %r10
    jmp     .Lc_loop

.Ldone_c:
    incq    %rbx
    jmp     .Li_loop

.Ldone_i:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    ret

    .size trmm, .-trmm
