    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = L, rdx = x, rcx = y

    # r13 = x base (constant)
    movq    %rdx, %r13

    # r8 = i = 0
    xorl    %r8d, %r8d

.outer_loop:
    # Check if i >= n, done
    cmpq    %rdi, %r8
    jge     .done

    # Compute row start offset: i * n * 8
    movq    %r8, %rax
    imulq   %rdi, %rax
    shlq    $3, %rax
    leaq    (%rsi,%rax), %r12   # r12 = L + i*n*8 (row start)

    # Output pointer: y + i*8
    leaq    (%rcx,%r8,8), %r14

    # Initialize vector accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0
    # Initialize scalar tail accumulator to 0
    vxorpd  %xmm3, %xmm3, %xmm3

    # j = 0
    xorl    %r9d, %r9d

    # Number of elements in this row = i+1
    leaq    1(%r8), %r15

    # Vector loop: process 4 at a time while we have >= 4 elements left
    cmpq    $4, %r15
    jl      .tail_loop

.vector_loop:
    # Check if j+4 <= i+1
    leaq    4(%r9), %rax
    cmpq    %r15, %rax
    jg      .tail_loop

    # Load 4 doubles from L[i][j..j+3]
    vmovupd (%r12), %ymm1

    # Load 4 doubles from x[j..j+3]
    vmovupd (%r13,%r9,8), %ymm2

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Advance
    addq    $32, %r12
    addq    $4, %r9
    jmp     .vector_loop

.tail_loop:
    # Scalar tail: process remaining elements
    cmpq    %r15, %r9
    jge     .reduce_row

    # Load scalar L[i][j] and x[j]
    movsd   (%r12), %xmm1
    movsd   (%r13,%r9,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm3

    # Advance
    addq    $8, %r12
    incq    %r9
    jmp     .tail_loop

.reduce_row:
    # Horizontal reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Add scalar tail accumulator
    vaddsd  %xmm3, %xmm0, %xmm0

    # Store result to y[i]
    movsd   %xmm0, (%r14)

    # Advance i
    incq    %r8
    jmp     .outer_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
