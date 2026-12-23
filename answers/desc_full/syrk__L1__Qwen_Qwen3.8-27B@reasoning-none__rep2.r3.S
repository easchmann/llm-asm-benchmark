    .text
    .globl syrk
    .type syrk, @function

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # System V x86-64:
    #   %rdi = n
    #   %rsi = m
    #   %rdx = C
    #   %rcx = A
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #
    # For each i from 0 to n-1:
    #   For each j from 0 to i:
    #     C[i][j] = beta * C[i][j] + alpha * (sum_k A[i][k] * A[j][k])
    #
    # Only lower triangle of C (j <= i) is updated.

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r15      # r15 = m
    movq    %rdx, %r12      # r12 = C
    movq    %rcx, %rbx      # rbx = A

    movq    %rsp, %rbp
    subq    $16, %rsp       # align stack to 16 bytes

    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta (wait, we only allocated 16 bytes, let me fix)

    # Actually, let's use more stack space to be safe
    addq    $16, %rsp       # undo for now, let's do it properly

    # Let me redo the stack frame properly
    addq    $16, %rbp       # compensate for the sub we did (since we're going to redo)

    # Actually, let's just redo this cleanly. Let me pop and start over with proper allocation.

    # Let me just redo the entire function body properly:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Redo with proper stack frame
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r15      # r15 = m
    movq    %rdx, %r12      # r12 = C
    movq    %rcx, %rbx      # rbx = A

    # Save alpha and beta to stack
    movq    %rsp, %rbp
    subq    $32, %rsp       # allocate 32 bytes for alpha and beta

    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta

    # Outer loop: i from 0 to n-1
    xorl    %eax, %eax      # i = 0
.Louter:
    cmpq    %rax, %r14
    jge     .Ldone

    # For this i, iterate j from 0 to i
    xorl    %ecx, %ecx      # j = 0
.Linner:
    cmpq    %rax, %rcx
    jg      .Lnext_i

    # Compute dot = sum_k A[i][k] * A[j][k]
    # Row i of A starts at: A + i * m
    # Row j of A starts at: A + j * m
    movq    %rax, %rdx
    imulq   %r15, %rdx      # rdx = i * m
    leaq    (%rbx, %rdx), %rdx   # rdx = &A[i][0]

    movq    %rcx, %rsi
    imulq   %r15, %rsi      # rsi = j * m
    leaq    (%rbx, %rsi), %rsi   # rsi = &A[j][0]

    # Compute dot product using SSE2
    # Initialize accumulator
    xorps   %xmm2, %xmm2    # accumulator = 0

    # Handle the main loop for 2-double chunks
    movq    %r15, %r8
    shrq    $1, %r8         # r8 = m / 2 (number of 2-double chunks)

    # Process r8 pairs
    testq   %r8, %r8
    jz      .Ldot_handle_odd

    movq    %r8, %r9
.Ldot_loop:
    movupd  (%rdx), %xmm3
    movupd  (%rsi), %xmm4
    mulpd   %xmm4, %xmm3
    addpd   %xmm3, %xmm2
    leaq    16(%rdx), %rdx
    leaq    16(%rsi), %rsi
    decq    %r9
    jnz     .Ldot_loop

.Ldot_handle_odd:
    # If m was odd, process the remaining single element
    testq   $1, %r15
    je      .Ldot_done

    movsd   (%rdx), %xmm3
    movsd   (%rsi), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2    # This adds to lane 0 only

.Ldot_done:
    # Sum the two lanes of xmm2
    shufpd  $1, %xmm2, %xmm3    # xmm3 = [sum1, sum0]
    addsd   %xmm3, %xmm2         # xmm2[0] = sum0 + sum1 = dot product

    # Now compute C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at C + i*n + j
    movq    %rax, %rdx
    imulq   %r14, %rdx      # rdx = i * n
    addq    %rcx, %rdx      # rdx = i * n + j
    leaq    (%r12, %rdx), %rdx   # rdx = &C[i][j]

    movsd   (%rdx), %xmm3
    movsd   -16(%rbp), %xmm4     # beta
    mulsd   %xmm4, %xmm3         # xmm3 = beta * C[i][j]
    movsd   -8(%rbp), %xmm4     # alpha
    mulsd   %xmm2, %xmm4         # xmm4 = alpha * dot
    addsd   %xmm3, %xmm4         # xmm4 = beta*C[i][j] + alpha*dot
    movsd   %xmm4, (%rdx)

    # Increment j
    incq    %rcx
    jmp     .Linner

.Lnext_i:
    incq    %rax
    jmp     .Louter

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
