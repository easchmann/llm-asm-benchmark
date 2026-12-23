    .globl syrk
    .type syrk, @function
    .p2align 4

    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V calling convention (x86-64 Linux):
    #   %rdi = n
    #   %rsi = m
    #   %rdx = alpha (64-bit)
    #   %rcx = beta (64-bit)
    #   %r8  = C
    #   %r9  = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    # Save n and m
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = m

    # Load alpha and beta into SSE registers
    # alpha is in %rdx as 64-bit, beta in %rcx as 64-bit
    movq    %rdx, %xmm6     # xmm6 = alpha
    movq    %rcx, %xmm7     # xmm7 = beta

    # Pointers
    movq    %r8, %r13       # r13 = C
    movq    %r9, %r14       # r14 = A

    # Outer loop: i from 0 to n-1
    xorl    %eax, %eax      # i = 0

    # If n <= 0, we're done
    cmpl    $0, %ebx
    jle     .Ldone

.Louter:
    # i is in %eax
    # First: multiply C[i][0..i] by beta
    # C[i][j] is at C + (i * n + j) * 8
    movslq  %eax, %r11
    imulq   %rbx, %r11      # r11 = i * n
    leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

    # Multiply C[i][0..i] by beta (i+1 elements)
    movl    %eax, %ecx      # ecx = i
    addl    $1, %ecx        # ecx = i + 1

.Lscale_loop:
    movsd   (%r15), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r15)
    addq    $8, %r15
    decl    %ecx
    jne     .Lscale_loop

    # Reset r15 to point to &C[i][0] for the accumulation
    movslq  %eax, %r11
    imulq   %rbx, %r11
    leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

    # Inner loop over k = 0 to m-1
    xorl    %edx, %edx      # k = 0
    testq   %r12, %r12
    jle     .Lk_done

.Lk_loop:
    # Load a_ik = A[i][k]
    # A[i][k] is at A + (i * m + k) * 8
    movslq  %eax, %r11
    imulq   %r12, %r11
    addq    %rdx, %r11
    leaq    (%r14,%r11,8), %r11
    movsd   (%r11), %xmm0     # xmm0 = a_ik

    # For j = 0 to i:
    #   C[i][j] += alpha * a_ik * A[j][k]
    # A[j][k] is at A + (j * m + k) * 8

    movl    %eax, %ecx      # ecx = j, starts at 0
    testl   %ecx, %ecx
    jle     .Lj_skip
    # Actually j goes from 0 to i inclusive, so i+1 iterations
    # If i >= 0, we always have at least 1 element (j=0)
    # Let me just always enter the loop

.Lj_loop:
    # Load A[j][k]
    imulq   %r12, %rcx      # rcx = j * m
    addq    %rdx, %rcx      # rcx = j * m + k
    leaq    (%r14,%rcx,8), %rcx
    movsd   (%rcx), %xmm1   # xmm1 = A[j][k]

    # Compute alpha * a_ik * A[j][k]
    # xmm0 = a_ik, xmm1 = A[j][k], xmm6 = alpha
    # We need to preserve a_ik for next j, so use a temp
    movsd   %xmm0, %xmm2    # xmm2 = a_ik (temp)
    mulsd   %xmm1, %xmm2    # xmm2 = a_ik * A[j][k]
    mulsd   %xmm6, %xmm2    # xmm2 = alpha * a_ik * A[j][k]

    # Add to C[i][j] which is at r15
    movsd   (%r15), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r15)

    addq    $8, %r15
    incl    %ecx
    cmpl    %eax, %ecx
    jle     .Lj_loop

.Lj_skip:
    # Next k
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lk_loop

.Lk_done:
    # Next i
    incl    %eax
    cmpl    %ebx, %eax
    jl      .Louter

.Ldone:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size syrk, .-syrk
