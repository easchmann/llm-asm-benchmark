.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    # Copy n to r14 and x pointer to r15 (preserve across outer loops)
    movq    %rdi, %r14       # r14 = n
    movq    %r8,  %r15       # r15 = x

    # Check for n == 0 (not possible per spec, but safe)
    testq   %r14, %r14
    jle     .done

    # Outer loop: i = 0 to n-1
    xorl    %r12d, %r12d     # r12 = i = 0

.outer_loop:
    # Compute row offsets: A_row = A + i*n*8, B_row = B + i*n*8
    movq    %r12, %rax
    imulq   %r14, %rax       # i*n
    leaq    (%rsi,%rax,8), %r10   # r10 = A_row
    leaq    (%rdx,%rax,8), %r11   # r11 = B_row

    # Initialize accumulators to 0.0
    vxorpd  %ymm6, %ymm6, %ymm6   # tmp_acc (vector)
    vxorpd  %ymm7, %ymm7, %ymm7   # y_acc (vector)
    # Scalar tail accumulators
    vxorpd  %xmm8, %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9

    # Vector loop: process 4 elements at a time
    movq    %r14, %r13       # j = 0
    movq    %r14, %rax
    andq    $3, %rax         # tail = n % 4
    
    # If n < 4, skip vector loop entirely
    cmpq    $4, %r14
    jl      .tail_loop

    # Main vector loop
    xorl    %r13d, %r13d     # vector j = 0

.vector_loop:
    # Check if j+4 <= n
    movq    %r13, %rax
    addq    $4, %rax
    cmpq    %r14, %rax
    jg      .tail_loop

    # Load 4 doubles from A, x, B
    vmovupd (%r10,%r13,8), %ymm1    # A[i*n + j..j+3]
    vmovupd (%r15,%r13,8), %ymm2    # x[j..j+3]

    vmulpd  %ymm1, %ymm2, %ymm3     # A*x
    vaddpd  %ymm3, %ymm6, %ymm6     # tmp_acc += A*x

    vmovupd (%r11,%r13,8), %ymm4    # B[i*n + j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm5     # B*x
    vaddpd  %ymm5, %ymm7, %ymm7     # y_acc += B*x

    addq    $4, %r13
    jmp     .vector_loop

.tail_loop:
    # Scalar tail: process remaining elements starting from j = r13
    movq    %r13, %rax
    addq    %r13, %rax      # save start index
    
.tail_loop_scalar:
    cmpq    %r14, %r13
    jge     .accumulate_done

    movq    %r13, %rax
    movsd   (%r10,%rax,8), %xmm10   # A[i*n + j]
    movsd   (%r15,%rax,8), %xmm11   # x[j]
    movsd   (%r11,%rax,8), %xmm12   # B[i*n + j]

    vmulsd  %xmm11, %xmm10, %xmm13
    vaddsd  %xmm13, %xmm8, %xmm8    # tmp_acc_scalar += A*x

    vmulsd  %xmm11, %xmm12, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9    # y_acc_scalar += B*x

    incq    %r13
    jmp     .tail_loop_scalar

.accumulate_done:
    # Combine vector and scalar accumulators
    # Sum the 4 lanes of ymm6
    vextractf128 $1, %ymm6, %xmm1
    vaddpd  %xmm1, %xmm6, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm3   # tmp_acc_total in low 64 bits

    # Sum the 4 lanes of ymm7
    vextractf128 $1, %ymm7, %xmm4
    vaddpd  %xmm4, %xmm7, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm6   # y_acc_total in low 64 bits

    # Add scalar tail accumulators
    vaddsd  %xmm8, %xmm3, %xmm3
    vaddsd  %xmm9, %xmm6, %xmm6

    # Store tmp[i] = tmp_acc_total
    movq    %r12, %rax
    movsd   %xmm3, (%rcx,%rax,8)

    # Compute y[i] = alpha * tmp_acc_total + beta * y_acc_total
    vmulsd  %xmm3, %xmm0, %xmm10
    vmulsd  %xmm6, %xmm1, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm10
    movq    %r12, %rax
    movsd   %xmm10, (%r9,%rax,8)

    # Increment i and loop
    incq    %r12
    cmpq    %r14, %r12
    jl      .outer_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
