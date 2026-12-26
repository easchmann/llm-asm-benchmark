    .globl syrk
    .type syrk, @function
    .p2align 4

    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V calling convention (x86-64 Linux):
    #   %rdi = n
    #   %rsi = m
    #   %rdx = alpha
    #   %rcx = beta
    #   %r8  = C
    #   %r9  = A
    #
    # C is n x n row-major. A is n x m row-major.
    # We update only the lower triangle (j <= i).
    #
    # Strategy:
    # For each i from 0 to n-1:
    #   1. Multiply C[i][0..i] by beta
    #   2. For each k from 0 to m-1:
    #        a_ik = A[i][k]
    #        For each j from 0 to i:
    #          C[i][j] += alpha * a_ik * A[j][k]
    #
    # We'll use scalar double-precision arithmetic with SSE2.
    # Since we need to access A[j][k] for varying j and k, and the access
    # pattern is somewhat irregular, a fully vectorized approach is complex.
    # We'll use a straightforward scalar implementation for correctness.

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = m
    movsd   %rdx, %xmm6     # xmm6 = alpha
    movsd   %rcx, %xmm7     # xmm7 = beta
    movq    %r8, %r13       # r13 = C
    movq    %r9, %r14       # r14 = A

    # Outer loop: i from 0 to n-1
    xorl    %eax, %eax      # i = 0

    # If n <= 0, we're done (but n >= 1 per spec)
    cmpl    $0, %ebx
    jle     .Ldone

.Louter:
    # i is in %eax
    # First: multiply C[i][0..i] by beta
    # C[i][j] is at C + (i * n + j) * 8
    # We need to compute base offset for row i: i * n * 8

    movslq  %eax, %r11
    imulq   %rbx, %r11      # r11 = i * n
    leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

    # Multiply C[i][0..i] by beta
    movl    %eax, %ecx      # ecx = i, will count down
    testl   %ecx, %ecx
    je      .Lscale_done
    # Actually, j goes from 0 to i inclusive, so that's i+1 elements
    addl    $1, %ecx        # ecx = i + 1

.Lscale_loop:
    movsd   (%r15), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r15)
    addq    $8, %r15
    decl    %ecx
    jne     .Lscale_loop

.Lscale_done:
    # Now the accumulation loops
    # For k = 0 to m-1:
    #   a_ik = A[i][k]
    #   For j = 0 to i:
    #     C[i][j] += alpha * a_ik * A[j][k]
    #
    # A[i][k] is at A + (i * m + k) * 8
    # A[j][k] is at A + (j * m + k) * 8

    # r13 already points to &C[i][0]
    # Let's reload since we may have advanced r15
    movslq  %eax, %r11
    imulq   %rbx, %r11
    leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

    xorl    %edx, %edx      # k = 0
    testq   %r12, %r12
    jle     .Linner_done

.Lk_loop:
    # Load a_ik = A[i][k]
    # A[i][k] = A + (i*m + k) * 8
    movslq  %eax, %r11
    imulq   %r12, %r11
    addq    %rdx, %r11
    leaq    (%r14,%r11,8), %r11
    movsd   (%r11), %xmm0     # xmm0 = a_ik

    # Now for j = 0 to i:
    #   C[i][j] += alpha * a_ik * A[j][k]
    #
    # A[j][k] = A + (j*m + k) * 8
    #
    # We'll iterate j from 0 to i
    movl    %eax, %ecx      # j will go from 0 to i
    # r15 points to C[i][0], and we need to go back to C[i][0]
    # Actually r15 was set to &C[i][0] above, but we used it for scaling.
    # Let's reload it.
    movslq  %eax, %r11
    imulq   %rbx, %r11
    leaq    (%r13,%r11,8), %r15   # r15 = &C[i][0]

    testl   %ecx, %ecx
    jle     .Lk_next

.Lj_loop:
    # j is in %ecx (starting at 0)
    # Load A[j][k]
    # A[j][k] = A + (j*m + k) * 8
    imulq   %r12, %rcx      # rcx = j * m
    addq    %rdx, %rcx      # rcx = j*m + k
    leaq    (%r14,%rcx,8), %rcx
    movsd   (%rcx), %xmm1   # xmm1 = A[j][k]

    # Compute alpha * a_ik * A[j][k]
    # xmm0 = a_ik, xmm1 = A[j][k], xmm6 = alpha
    mulsd   %xmm1, %xmm0    # xmm0 = a_ik * A[j][k]
    mulsd   %xmm6, %xmm0    # xmm0 = alpha * a_ik * A[j][k]

    # Add to C[i][j] which is at r15 + j*8
    # But r15 points to C[i][0], so C[i][j] is at r15 + j*8
    # We can just advance r15 as we go
    movsd   (%r15), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r15)

    addq    $8, %r15
    incl    %ecx
    cmpl    %eax, %ecx
    jle     .Lj_loop

.Lk_next:
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lk_loop

.Linner_done:
    # Next i
    incl    %eax
    cmpl    %ebx, %eax
    jl      .Louter

.Ldone:
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size syrk, .-syrk
