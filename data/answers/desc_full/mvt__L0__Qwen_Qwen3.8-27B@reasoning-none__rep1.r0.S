    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Arguments:
    # %rdi = n
    # %rsi = x1 (double*)
    # %rdx = x2 (double*)
    # %rcx = y_1 (const double*)
    # %r8 = y_2 (const double*)
    # %r9 = A (const double*)
    #
    # We need to compute:
    # for i in [0,n):
    #   for j in [0,n):
    #     x1[i] += A[i*n + j] * y_1[j]
    # for i in [0,n):
    #   for j in [0,n):
    #     x2[i] += A[j*n + i] * y_2[j]
    #
    # Save callee-saved registers we use: %rbx, %r12, %r13, %r14, %r15, %rbp
    # We'll use vector registers for computation.
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r12          # extra push for alignment or just save
    
    # Let's reconsider register usage. We have:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8 = y_2
    # %r9 = A
    
    # We'll save n, x1, x2, y_1, y_2, A into callee-saved registers
    # %rbx = n
    # %r12 = x1
    # %r13 = x2
    # %r14 = y_1
    # %r15 = y_2
    # %rbp = A
    
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    movq    %r8,  %r15
    movq    %r9,  %rbp
    
    # We already pushed %r12 twice, let's fix. Actually let me redo the push.
    # Pop the extra %r12 we pushed (it's on top)
    popq    %rax
    
    # Now compute x1[i] += sum_j A[i*n+j] * y_1[j] for all i
    # This is: x1 = x1 + A * y_1
    
    # Loop over i
    movq    $0, %rax       # i = 0
    
    .Lx1_loop:
    cmpq    %rbx, %rax
    jge     .Lx1_done
    
    # For this i, compute sum = sum_j A[i*n+j] * y_1[j]
    # Then x1[i] += sum
    
    movq    %rax, %rcx     # j = 0
    movsd   (%r12,%rax,8), %xmm0   # x1[i]
    
    .Lx1_inner:
    cmpq    %rbx, %rcx
    jge     .Lx1_inner_done
    
    # A[i*n + j] is at A + (i*n + j)*8
    # i*n + j = rax*rbx + rcx
    movq    %rax, %r11
    imulq   %rbx, %r11
    addq    %rcx, %r11
    shrq    $3, %r11       # divide by 8 to get element index
    
    movsd   (%rbp,%r11,8), %xmm1
    movsd   (%r14,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rcx
    jmp     .Lx1_inner
    
    .Lx1_inner_done:
    movsd   %xmm0, (%r12,%rax,8)
    
    incq    %rax
    jmp     .Lx1_loop
    
    .Lx1_done:
    # Now compute x2[i] += sum_j A[j*n+i] * y_2[j] for all i
    # This is: x2 = x2 + A^T * y_2
    
    movq    $0, %rax       # i = 0
    
    .Lx2_loop:
    cmpq    %rbx, %rax
    jge     .Lx2_done
    
    # For this i, compute sum = sum_j A[j*n+i] * y_2[j]
    # Then x2[i] += sum
    
    movq    %rax, %rcx     # j = 0
    movsd   (%r13,%rax,8), %xmm0   # x2[i]
    
    .Lx2_inner:
    cmpq    %rbx, %rcx
    jge     .Lx2_inner_done
    
    # A[j*n + i] is at A + (j*n + i)*8
    # j*n + i = rcx*rbx + rax
    movq    %rcx, %r11
    imulq   %rbx, %r11
    addq    %rax, %r11
    shrq    $3, %r11       # divide by 8 to get element index
    
    movsd   (%rbp,%r11,8), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rcx
    jmp     .Lx2_inner
    
    .Lx2_inner_done:
    movsd   %xmm0, (%r13,%rax,8)
    
    incq    %rax
    jmp     .Lx2_loop
    
    .Lx2_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size mvt, .-mvt
