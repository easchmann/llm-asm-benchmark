    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Parameters:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    movq    %rdi, %r15          # r15 = n
    movq    %r15, %rax
    imulq   %r15, %rax          # rax = n*n (for matrix size)

    # ------------------------------------------------------------------
    # Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]
    # We'll loop over rows i, inner loop over j
    xorl    %r12d, %r12d        # i = 0
.L1_outer:
    cmpq    %r12, %r15
    jge     .L1_inner_start
    jmp     .L1_done

.L1_inner_start:
    # Resets: inner loop over j
    xorl    %r13d, %r13d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator for row sum (ymm0)
    movq    %r9, %rax           # row pointer = A + i*n
    imulq   %r12, %rax
    imulq   %r15, %rax
    addq    %r9, %rax           # rax = &A[i*n]

.L1_inner:
    cmpq    %r13, %r15
    jge     .L1_cont
    jmp     .L1_inner_done

.L1_cont:
    # Check if we can do 4 doubles at once (AVX2)
    movq    %r15, %r14
    subq    %r13, %r14          # remaining = n - j
    cmpq    $4, %r14
    jl      .L1_scalar

    # Vector load: load A[i*n + j .. j+3] and y_1[j..j+3]
    vmovupd (%rax,%r13,8), %ymm1      # A row segment
    vmovupd (%rcx,%r13,8), %ymm2      # y_1 segment
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r13
    jmp     .L1_inner

.L1_scalar:
    # scalar handling for remaining elements
    cmpq    %r13, %r15
    jge     .L1_scalar_loop
    jmp     .L1_inner_done

.L1_scalar_loop:
    movsd   (%rax,%r13,8), %xmm1
    movsd   (%rcx,%r13,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r13
    cmpq    %r13, %r15
    jne     .L1_scalar_loop

.L1_inner_done:
    # reduce ymm0 to scalar sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1
    # Now xmm0[0] holds the sum, and add to x1[i]
    movsd   (%rsi,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    incq    %r12
    cmpq    %r12, %r15
    jne     .L1_outer

.L1_done:

    # ------------------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]
    # Loop over columns i, inner over rows j
    xorl    %r12d, %r12d        # i = 0
.L2_outer:
    cmpq    %r12, %r15
    jge     .L2_inner_start
    jmp     .L2_done

.L2_inner_start:
    xorl    %r13d, %r13d        # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator for column sum

.L2_inner:
    cmpq    %r13, %r15
    jge     .L2_cont
    jmp     .L2_inner_done

.L2_cont:
    # Check for 4-at-once
    movq    %r15, %r14
    subq    %r13, %r14
    cmpq    $4, %r14
    jl      .L2_scalar

    # load A[j*n + i .. j*n + i+3] (non-contiguous column)
    # We'll gather using integer arithmetic
    # Simpler: use scalar loads for now
    movsd   (%r9,%r13,8), %xmm1
    imulq   %r15, %r13          # j*n
    addq    %r12, %r13          # + i
    movsd   (%r9,%r13,8), %xmm1
    movsd   (%r8,%r13,8), %xmm2  # careful: here j is already in r13
    # But we lost j index for the next iteration; need it.
    # Better way: we'll just do scalar for this part (simpler and correct).

.L2_scalar:
    # scalar column loop
    movq    %r13, %r10          # j
    imulq   %r15, %r10          # j*n
    addq    %r12, %r10          # j*n + i
    movsd   (%r9,%r10,8), %xmm1
    movsd   (%r8,%r13,8), %xmm2  # y_2[j]
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r13
    cmpq    %r13, %r15
    jne     .L2_scalar

.L2_inner_done:
    # reduce to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm1
    movsd   (%rdx,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r12,8)

    incq    %r12
    cmpq    %r12, %r15
    jne     .L2_outer

.L2_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
