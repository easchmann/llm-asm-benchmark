.globl mvt
.type mvt, @function
mvt:
    # Arguments (System V AMD64):
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      # r15 = n
    movq    %rsi, %r14      # r14 = x1
    movq    %rdx, %r13      # r13 = x2
    movq    %rcx, %r12      # r12 = y_1
    movq    %r8,  %rbx      # rbx = y_2
    movq    %r9,  %rbp      # rbp = A

    # Check if n == 0
    cmpq    $0, %r15
    je      .Ldone

    # First double loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    xorl    %ecx, %ecx      # i = 0

.Lloop1:
    # For each i, compute dot product of row i of A with y_1
    # acc = 0.0
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx      # j = 0

    # We'll process j in a loop
    movq    %r15, %r10      # r10 = n (for inner loop bound)

.Lloop1_inner:
    # a = A[i*n + j], b = y_1[j]
    # offset for A: i*n + j
    # We need to compute i*n + j
    # Let's precompute base of row i: i*n
    # Actually, let's just compute the address each iteration
    # A + (i*n + j) * 8

    # Compute index = i*n + j
    # i is in %ecx, n in %r15, j in %edx
    # index = ecx * r15 + edx

    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    # rax = index = i*n + j

    # A + rax*8
    leaq    (%rbp, %rax, 8), %rax
    movsd   (%rax), %xmm1     # A[i*n+j]

    # y_1 + j*8
    leaq    (%r12, %rdx, 8), %r9
    movsd   (%r9), %xmm2       # y_1[j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # j++
    incl    %edx
    cmpl    %ecx, %edx   # wait, ecx is i... 
    # Actually n is in %r15, but we need to compare j with n
    # Let me fix: compare j with n
    movq    %r15, %r11
    cmpq    %r11, %rdx
    jl      .Lloop1_inner

    # x1[i] += acc
    # x1 + i*8
    leaq    (%r14, %rcx, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    # i++
    incl    %ecx
    cmpq    %r15, %rcx
    jl      .Lloop1

    # Second double loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    xorl    %ecx, %ecx      # i = 0

.Lloop2:
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx      # j = 0

.Lloop2_inner:
    # a = A[j*n + i], b = y_2[j]
    # index = j*n + i
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    leaq    (%rbp, %rax, 8), %rax
    movsd   (%rax), %xmm1     # A[j*n+i]

    leaq    (%rbx, %rdx, 8), %r9
    movsd   (%r9), %xmm2       # y_2[j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incl    %edx
    cmpq    %r15, %rdx
    jl      .Lloop2_inner

    # x2[i] += acc
    leaq    (%r13, %rcx, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    incl    %ecx
    cmpq    %r15, %rcx
    jl      .Lloop2

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
