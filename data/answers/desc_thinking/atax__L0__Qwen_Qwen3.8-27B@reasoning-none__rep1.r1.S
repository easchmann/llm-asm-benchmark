    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Load arguments
    # %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
    movq    %rdi, %rbx      # rbx = m
    movq    %rsi, %r12      # r12 = n
    movq    %rdx, %r13      # r13 = A
    movq    %rcx, %r14      # r14 = x
    movq    %r8,  %r15      # r15 = y
    movq    %r9,  %r10      # r10 = tmp

    # Initialize y[0..n-1] = 0.0
    movq    %r12, %rax      # rax = n
    testq   %rax, %rax
    jz      .done_init_y
    xorpd   %xmm0, %xmm0
    leaq    0(%r15), %rdi   # rdi = y
    # Use scalar loop for simplicity
.zero_y_loop:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .zero_y_loop
.done_init_y:

    # Main loop: for i = 0 to m-1
    movq    $0, %r11        # r11 = i
    cmpq    %rbx, %r11
    jge     .done_main
.main_loop:
    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # A row i starts at A + i*n
    movq    %r12, %rax
    imulq   %r11, %rax
    addq    %r13, %rax      # rax = &A[i*n]
    
    # Accumulate in xmm0
    xorpd   %xmm0, %xmm0
    
    movq    $0, %rcx        # rcx = j
    movq    %r12, %r8       # r8 = n (loop bound)
    cmpq    %r8, %rcx
    jge     .dot_done
.dot_loop:
    # Load A[i*n+j] from rax + rcx*8
    movsd   (%rax, %rcx, 8), %xmm1
    # Load x[j] from r14 + rcx*8
    movsd   (%r14, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .dot_loop
.dot_done:
    # Store tmp[i]
    movsd   %xmm0, (%r10, %r11, 8)
    
    # Update y[j] += A[i*n+j] * tmp[i] for j=0..n-1
    # xmm0 = tmp[i]
    movq    $0, %rcx
    movq    %r12, %r8       # r8 = n (loop bound)
    cmpq    %r8, %rcx
    jge     .y_update_done
.y_update_loop:
    # Load A[i*n+j]
    movsd   (%rax, %rcx, 8), %xmm1
    # Multiply by tmp[i]
    mulsd   %xmm0, %xmm1
    # Load y[j]
    movsd   (%r15, %rcx, 8), %xmm2
    # Add
    addsd   %xmm1, %xmm2
    # Store y[j]
    movsd   %xmm2, (%r15, %rcx, 8)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .y_update_loop
.y_update_done:
    
    incq    %r11
    cmpq    %rbx, %r11
    jl      .main_loop
.done_main:

    # Restore registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
