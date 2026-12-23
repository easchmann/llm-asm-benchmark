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
    # We compute:
    # x1[i] += sum_j A[i*n+j] * y_1[j]  (x1 = x1 + A * y_1)
    # x2[i] += sum_j A[j*n+i] * y_2[j]  (x2 = x2 + A^T * y_2)
    #
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    
    # Save arguments to callee-saved registers
    movq    %rdi, %rbx    # n
    movq    %rsi, %r12    # x1
    movq    %rdx, %r13    # x2
    movq    %rcx, %r14    # y_1
    movq    %r8,  %r15    # y_2
    movq    %r9,  %rbp    # A
    
    # First part: x1[i] += sum_j A[i*n+j] * y_1[j]
    movq    $0, %rax      # i = 0
    
    .Lx1_loop:
    cmpq    %rbx, %rax
    jge     .Lx1_done
    
    # For this i, compute sum = sum_j A[i*n+j] * y_1[j]
    # x1[i] += sum
    
    movq    $0, %rcx      # j = 0
    movsd   (%r12,%rax,8), %xmm0   # x1[i]
    
    .Lx1_inner:
    cmpq    %rbx, %rcx
    jge     .Lx1_inner_done
    
    # A[i*n + j] is at A + (i*n + j)*8
    # Compute i*n + j in %r11
    movq    %rax, %r11
    imulq   %rbx, %r11    # i*n
    addq    %rcx, %r11    # i*n + j
    
    # A is array of doubles, so offset is (i*n+j)*8
    movsd   (%rbp,%r11,8), %xmm1   # A[i*n+j]
    movsd   (%r14,%rcx,8), %xmm2   # y_1[j]
    mulsd   %xmm2, %xmm1           # A[i*n+j] * y_1[j]
    addsd   %xmm1, %xmm0           # accumulate
    
    incq    %rcx
    jmp     .Lx1_inner
    
    .Lx1_inner_done:
    movsd   %xmm0, (%r12,%rax,8)   # x1[i] = updated value
    
    incq    %rax
    jmp     .Lx1_loop
    
    .Lx1_done:
    # Second part: x2[i] += sum_j A[j*n+i] * y_2[j]
    movq    $0, %rax      # i = 0
    
    .Lx2_loop:
    cmpq    %rbx, %rax
    jge     .Lx2_done
    
    # For this i, compute sum = sum_j A[j*n+i] * y_2[j]
    # x2[i] += sum
    
    movq    $0, %rcx      # j = 0
    movsd   (%r13,%rax,8), %xmm0   # x2[i]
    
    .Lx2_inner:
    cmpq    %rbx, %rcx
    jge     .Lx2_inner_done
    
    # A[j*n + i] is at A + (j*n + i)*8
    # Compute j*n + i in %r11
    movq    %rcx, %r11
    imulq   %rbx, %r11    # j*n
    addq    %rax, %r11    # j*n + i
    
    movsd   (%rbp,%r11,8), %xmm1   # A[j*n+i]
    movsd   (%r15,%rcx,8), %xmm2   # y_2[j]
    mulsd   %xmm2, %xmm1           # A[j*n+i] * y_2[j]
    addsd   %xmm1, %xmm0           # accumulate
    
    incq    %rcx
    jmp     .Lx2_inner
    
    .Lx2_inner_done:
    movsd   %xmm0, (%r13,%rax,8)   # x2[i] = updated value
    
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
