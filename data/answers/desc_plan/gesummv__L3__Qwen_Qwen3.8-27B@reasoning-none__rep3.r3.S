    .globl gesummv
    .text
    .p2align 4

gesummv:
    # Save callee-saved registers
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r10

    # At function entry:
    # %rsp + 0  = return address
    # %rsp + 8  = 7th arg (x)
    # %rsp + 16 = 8th arg (y)
    # After 8 pushes (64 bytes), original %rsp is at current %rsp + 64
    # So: x is at %rsp + 64 + 8 = %rsp + 72
    #     y is at %rsp + 64 + 16 = %rsp + 80

    movq    %rdi, %r11          # r11 = n
    movq    %rcx, %r12          # r12 = A
    movq    %r8,  %r13          # r13 = B
    movq    %r9,  %r14          # r14 = tmp
    movq    72(%rsp), %r15      # r15 = x
    movq    80(%rsp), %rbp      # rbp = y
    movsd   %xmm0, %xmm2        # xmm2 = alpha
    movsd   %xmm1, %xmm3        # xmm3 = beta

    # Compute stride = n * 8
    movq    %r11, %r10
    shlq    $3, %r10            # r10 = stride

    # ----------------------------------------------------------------------
    # Phase 1: Compute tmp[i] = dot(A[i], x)
    # ----------------------------------------------------------------------
    movq    %r12, %rax          # rax = pointer to current row of A
    movq    %r14, %rcx          # rcx = pointer to current tmp[i]
    movq    %r11, %rdx          # rdx = outer loop counter (n)

.p1_outer:
    testq   %rdx, %rdx
    je      .p1_done

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = vector accumulator
    vxorpd  %xmm1, %xmm1, %xmm1 # xmm1 = scalar remainder accumulator

    movq    %r11, %r9           # r9 = inner loop counter (j = n)
    movq    %rax, %rsi          # rsi = pointer into A row
    movq    %r15, %rdi          # rdi = pointer into x

    # Vector loop for dot product
    cmpq    $4, %r9
    jb      .p1_scalar

.p1_vec:
    vmovupd (%rsi), %ymm4       # Load A[i][j..j+3] (unaligned)
    vmovupd (%rdi), %ymm5       # Load x[j..j+3] (unaligned)
    vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = A * x
    vaddpd  %ymm4, %ymm0, %ymm0 # vacc += A * x
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %r9
    cmpq    $4, %r9
    jge     .p1_vec

.p1_scalar:
    testq   %r9, %r9
    je      .p1_reduce

.p1_scalar_loop:
    movsd   (%rsi), %xmm4
    movsd   (%rdi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r9
    jne     .p1_scalar_loop

.p1_reduce:
    # Horizontal sum of ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm4
    addsd   %xmm1, %xmm4        # xmm4 = total dot product

    # Store to tmp[i]
    movsd   %xmm4, (%rcx)

    # Advance pointers
    addq    %r10, %rax          # rax += stride
    addq    $8, %rcx            # rcx += 8
    decq    %rdx
    jmp     .p1_outer

.p1_done:
    # ----------------------------------------------------------------------
    # Phase 2: Compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    # ----------------------------------------------------------------------
    movq    %r13, %rax          # rax = pointer to current row of B
    movq    %r14, %rcx          # rcx = pointer to current tmp[i] (reset to start)
    movq    %rbp, %rbx          # rbx = pointer to current y[i]
    movq    %r11, %rdx          # rdx = outer loop counter (n)

.p2_outer:
    testq   %rdx, %rdx
    je      .done

    # Compute dot product of B[i] and x
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1

    movq    %r11, %r9           # r9 = inner loop counter
    movq    %rax, %rsi          # rsi = pointer into B row
    movq    %r15, %rdi          # rdi = pointer into x

    cmpq    $4, %r9
    jb      .p2_scalar

.p2_vec:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %r9
    cmpq    $4, %r9
    jge     .p2_vec

.p2_scalar:
    testq   %r9, %r9
    je      .p2_reduce

.p2_scalar_loop:
    movsd   (%rsi), %xmm4
    movsd   (%rdi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r9
    jne     .p2_scalar_loop

.p2_reduce:
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm4
    addsd   %xmm1, %xmm4        # xmm4 = dot(B[i], x)

    # Load tmp[i]
    movsd   (%rcx), %xmm5       # xmm5 = tmp[i]

    # Compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    mulsd   %xmm2, %xmm5        # xmm5 = alpha * tmp[i]
    mulsd   %xmm3, %xmm4        # xmm4 = beta * dot(B[i], x)
    addsd   %xmm4, %xmm5        # xmm5 = result

    # Store to y[i]
    movsd   %xmm5, (%rbx)

    # Advance pointers
    addq    %r10, %rax          # rax += stride
    addq    $8, %rcx            # rcx += 8
    addq    $8, %rbx            # rbx += 8
    decq    %rdx
    jmp     .p2_outer

.done:
    # Restore callee-saved registers
    popq    %r10
    popq    %r11
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
