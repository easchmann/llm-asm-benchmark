    .text
    .globl mvt
    .p2align 4
    .type mvt, @function
    .size mvt, .-mvt

mvt:
    # System V calling convention (x86-64 Linux):
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    
    # Compute:
    #   x1[i] += sum_j A[i*n + j] * y_1[j]
    #   x2[j] += sum_i A[i*n + j] * y_2[i]

    # Save callee-saved registers and set up frame
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rdx
    pushq   %rcx
    pushq   %rsi
    pushq   %rdi
    
    # Assign registers for convenience:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A
    
    testq   %rdi, %rdi
    jz      .Lmvt_end
    
    # ---- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    # %rdi = n (unchanged)
    # Use: %rbx for outer loop index i
    #      %r12 for inner loop index j
    #      %r13 for base pointer to current row of A
    #      %r14 for y_1 pointer
    #      %r15 for x1 pointer
    
    movq    %rsi, %r15       # r15 = x1
    movq    %rcx, %r14       # r14 = y_1
    movq    %r9,  %r13       # r13 = A (base)
    
    xorq    %rbx, %rbx       # i = 0
.Lmvt_x1_outer:
    cmpq    %rdi, %rbx
    jge     .Lmvt_x1_done
    
    # Set up pointers for this row
    movq    %rdi, %rax
    imulq   %rbx, %rax       # rax = i * n
    leaq    (%r13, %rax, 8), %r13  # r13 = &A[i*n]
    
    # Compute dot product of row i of A with y_1
    xorps   %xmm0, %xmm0     # sum = 0
    xorq    %r12, %r12       # j = 0
.Lmvt_x1_inner:
    cmpq    %rdi, %r12
    jge     .Lmvt_x1_inner_done
    
    # Load A[i*n + j]
    movsd   (%r13, %r12, 8), %xmm1
    # Load y_1[j]
    movsd   (%r14, %r12, 8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to sum
    addsd   %xmm1, %xmm0
    
    incq    %r12
    jmp     .Lmvt_x1_inner
    
.Lmvt_x1_inner_done:
    # x1[i] += sum
    leaq    (%r15, %rbx, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    
    incq    %rbx
    jmp     .Lmvt_x1_outer
    
.Lmvt_x1_done:
    # ---- Part 2: x2[j] += sum_i A[i*n+j] * y_2[i] ----
    # %rdi = n (unchanged)
    # Use: %rbx for outer loop index j
    #      %r12 for inner loop index i
    #      %r14 for y_2 pointer
    #      %r15 for x2 pointer
    #      %r13 for A base
    
    movq    %rdx, %r15       # r15 = x2
    movq    %r8,  %r14       # r14 = y_2
    movq    %r9,  %r13       # r13 = A (base)
    
    xorq    %rbx, %rbx       # j = 0
.Lmvt_x2_outer:
    cmpq    %rdi, %rbx
    jge     .Lmvt_x2_done
    
    # For column j, sum over i of A[i*n+j] * y_2[i]
    xorps   %xmm0, %xmm0     # sum = 0
    xorq    %r12, %r12       # i = 0
.Lmvt_x2_inner:
    cmpq    %rdi, %r12
    jge     .Lmvt_x2_inner_done
    
    # Compute index: i*n + j
    movq    %rdi, %rax
    imulq   %r12, %rax       # rax = i * n
    addq    %rbx, %rax       # rax = i*n + j
    
    # Load A[i*n + j]
    movsd   (%r13, %rax, 8), %xmm1
    # Load y_2[i]
    movsd   (%r14, %r12, 8), %xmm2
    # Multiply
    mulsd   %xmm2, %xmm1
    # Add to sum
    addsd   %xmm1, %xmm0
    
    incq    %r12
    jmp     .Lmvt_x2_inner
    
.Lmvt_x2_inner_done:
    # x2[j] += sum
    leaq    (%r15, %rbx, 8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    
    incq    %rbx
    jmp     .Lmvt_x2_outer
    
.Lmvt_x2_done:
.Lmvt_end:
    popq    %rdi
    popq    %rsi
    popq    %rcx
    popq    %rdx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
