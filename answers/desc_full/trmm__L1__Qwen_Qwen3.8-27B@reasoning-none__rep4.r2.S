    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments (System V AMD64):
    # %rdi = m (long)
    # %rsi = n (long)
    # %xmm0 = alpha (double)
    # %rdx = A (const double *)
    # %rcx = B (double *)
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    
    # Setup:
    # %rbx = m
    # %r12 = n
    # %r13 = A pointer
    # %r14 = B pointer
    # %xmm0 = alpha
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    
    # i = 0
    xorl    %r15d, %r15d
    
.row_loop:
    # if i >= m, done
    cmpq    %r15, %rbx
    jge     .done
    
    # j = 0
    xorl    %r11d, %r11d
    
.col_loop:
    # if j >= n, next i
    cmpq    %r11, %r12
    jge     .next_i
    
    # Compute B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # then multiply by alpha
    
    # B[i][j] address: B + (i*n + j) * 8
    movq    %r15, %rax
    mulq    %r12          # rax = i * n
    addq    %r11, %rax    # rax = i*n + j
    leaq    (, %rax, 8), %rax  # rax = (i*n+j)*8
    addq    %r14, %rax    # rax = &B[i][j]
    
    movsd   (%rax), %xmm1 # xmm1 = B[i][j]
    
    # Sum loop: k from i+1 to m-1
    leaq    1(%r15), %r10 # k = i + 1
    
.summ_loop:
    cmpq    %r10, %rbx
    jge     .apply_alpha
    
    # A[k][i] address: A + (k*m + i) * 8
    movq    %r10, %rax
    mulq    %rbx          # rax = k * m
    addq    %r15, %rax    # rax = k*m + i
    leaq    (, %rax, 8), %rax  # rax = (k*m+i)*8
    addq    %r13, %rax    # rax = &A[k][i]
    movsd   (%rax), %xmm2 # xmm2 = A[k][i]
    
    # B[k][j] address: B + (k*n + j) * 8
    movq    %r10, %rax
    mulq    %r12          # rax = k * n
    addq    %r11, %rax    # rax = k*n + j
    leaq    (, %rax, 8), %rax  # rax = (k*n+j)*8
    addq    %r14, %rax    # rax = &B[k][j]
    movsd   (%rax), %xmm3 # xmm3 = B[k][j]
    
    # xmm1 += A[k][i] * B[k][j]
    mulsd   %xmm3, %xmm2  # xmm2 = A[k][i] * B[k][j]
    addsd   %xmm2, %xmm1  # xmm1 += product
    
    incq    %r10
    jmp     .summ_loop
    
.apply_alpha:
    # xmm1 = alpha * sum
    mulsd   %xmm0, %xmm1  # xmm1 = alpha * xmm1
    
    # Store back to B[i][j]
    movq    %r15, %rax
    mulq    %r12          # rax = i * n
    addq    %r11, %rax    # rax = i*n + j
    leaq    (, %rax, 8), %rax  # rax = (i*n+j)*8
    addq    %r14, %rax    # rax = &B[i][j]
    movsd   %xmm1, (%rax)
    
    incq    %r11
    jmp     .col_loop
    
.next_i:
    incq    %r15
    jmp     .row_loop
    
.done:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
