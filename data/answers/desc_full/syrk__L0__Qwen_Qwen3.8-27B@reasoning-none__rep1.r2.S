    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention for x86-64 Linux:
    #   %rdi = n
    #   %rsi = m
    #   %rdx = C
    #   %rcx = A
    #   %xmm0 = alpha
    #   %xmm1 = beta

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up frame pointer
    movq    %rsp, %rbp

    # Store arguments in callee-saved registers
    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = m
    movq    %rdx, %r14     # r14 = C pointer
    movq    %rcx, %r15     # r15 = A pointer

    # alpha and beta are in %xmm0 and %xmm1
    # We'll use %xmm2 = alpha, %xmm3 = beta
    movsd   %xmm0, %xmm2   # xmm2 = alpha
    movsd   %xmm1, %xmm3   # xmm3 = beta

    # Main loop: for i = 0 to n-1
    xorq    %rax, %rax     # rax = i (loop index)

.L_outer_loop:
    cmpq    %rax, %r12
    jge     .L_done

    # i = %rax
    # Row i of C: &C[i*n] 
    # Row i of A: &A[i*m]

    # Compute base pointers for row i
    movq    %rax, %rbx
    imulq   %r12, %rbx     # rbx = i * n
    leaq    (%r14, %rbx, 8), %rdx   # rdx = &C[i][0] (byte pointer)

    movq    %rax, %rcx
    imulq   %r13, %rcx     # rcx = i * m
    leaq    (%r15, %rcx, 8), %rsi   # rsi = &A[i][0] (byte pointer)

    # Step 1: Multiply C[i][0..i] by beta
    # for j = 0 to i: C[i][j] *= beta
    # C[i][j] is at rdx + j*8 bytes
    movq    %rax, %rcx        # rcx = i, will use as j upper bound
    xorq    %r8, %r8          # r8 = j
.L_scale_loop:
    cmpq    %r8, %rcx
    jg      .L_scale_done
    # rdx + r8*8
    movsd   (%rdx, %r8, 8), %xmm4
    mulsd   %xmm3, %xmm4      # xmm4 *= beta
    movsd   %xmm4, (%rdx, %r8, 8)
    incq    %r8
    jmp     .L_scale_loop
.L_scale_done:

    # Step 2: for k = 0 to m-1:
    #   for j = 0 to i:
    #       C[i][j] += alpha * A[i][k] * A[j][k]
    #
    # A[i][k] is at rsi + k*8
    # A[j][k] is at A + j*m + k = r15 + (j*m + k)*8

    xorq    %r8, %r8          # r8 = k
.L_k_loop:
    cmpq    %r8, %r13
    jge     .L_k_done

    # Load A[i][k]
    movsd   (%rsi, %r8, 8), %xmm5    # xmm5 = A[i][k]
    # Multiply by alpha: xmm5 = A[i][k] * alpha
    mulsd   %xmm2, %xmm5                # xmm5 = A[i][k] * alpha

    # Inner loop over j = 0 to i
    movq    %rax, %rcx        # rcx = i (upper bound for j)
    xorq    %r9, %r9          # r9 = j
.L_j_loop:
    cmpq    %r9, %rcx
    jg      .L_j_done

    # A[j][k] is at A + j*m + k = r15 + (j*m + k)*8
    # Compute j*m + k
    movq    %r9, %r10
    imulq   %r13, %r10        # r10 = j * m
    addq    %r8, %r10         # r10 = j * m + k

    # Address = r15 + r10 * 8
    leaq    (%r15, %r10, 8), %r11   # r11 = &A[j][k]

    # Load A[j][k]
    movsd   (%r11), %xmm4
    # xmm4 = A[j][k] * (A[i][k] * alpha)
    mulsd   %xmm5, %xmm4

    # Add to C[i][j] at rdx + j*8
    movsd   (%rdx, %r9, 8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rdx, %r9, 8)

    incq    %r9
    jmp     .L_j_loop
.L_j_done:
    incq    %r8
    jmp     .L_k_loop
.L_k_done:

    # Next i
    incq    %rax
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
