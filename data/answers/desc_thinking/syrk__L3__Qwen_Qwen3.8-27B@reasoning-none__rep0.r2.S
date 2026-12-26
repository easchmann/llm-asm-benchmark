    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C
    # r8  = A
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save alpha and beta to stack
    subq    $32, %rsp
    movsd   %xmm0, (%rsp)      # save alpha
    movsd   %xmm1, 8(%rsp)     # save beta
    
    # r12 = n, r13 = m, r14 = C, r15 = A
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %r8,  %r15
    
    # Pre-load alpha and beta into XMM registers for repeated use
    # We'll use xmm5 for alpha, xmm6 for beta
    
    # i loop: i = 0 to n-1
    xorq    %r11, %r11         # r11 = i
    .L_i_loop:
    # r11 = i
    # k loop: k = 0 to i
    xorq    %r10, %r10         # r10 = k
    .L_k_loop:
    # r10 = k
    # Compute dot product of A[i] and A[k]
    # A[i] is at r15 + i*m*8, A[k] is at r15 + k*m*8
    
    movq    %r11, %rax
    imulq   %r13, %rax           # rax = i * m
    leaq    (%r15, %rax, 8), %rax  # rax = &A[i][0]
    
    movq    %r10, %rcx
    imulq   %r13, %rcx           # rcx = k * m
    leaq    (%r15, %rcx, 8), %rcx  # rcx = &A[k][0]
    
    # Initialize dot product accumulator
    xorpd   %xmm3, %xmm3
    
    movq    %r13, %r9           # r9 = m
    .L_dot_loop:
    movupd  (%rax), %xmm0
    movupd  (%rcx), %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm3
    addq    $16, %rax
    addq    $16, %rcx
    subq    $2, %r9
    jg      .L_dot_loop
    
    # Handle odd remaining element
    testq   %r9, %r9
    jz      .L_dot_done
    
    movsd   (%rax), %xmm0
    movsd   (%rcx), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    .L_dot_done:
    
    # Sum the two 64-bit halves of xmm3
    movhlps %xmm3, %xmm4
    addsd   %xmm4, %xmm3
    
    # C[i][k] is at r14 + (i*n + k)*8
    movq    %r11, %rax
    imulq   %r12, %rax           # rax = i * n
    addq    %r10, %rax           # rax = i*n + k
    leaq    (%r14, %rax, 8), %rax  # rax = &C[i][k]
    
    # Load beta and alpha from stack
    movsd   8(%rsp), %xmm5      # beta
    movsd   (%rsp), %xmm6       # alpha
    
    movsd   (%rax), %xmm0       # C[i][k]
    mulsd   %xmm5, %xmm0        # C[i][k] * beta
    mulsd   %xmm6, %xmm3        # dot * alpha
    addsd   %xmm3, %xmm0        # beta*C + alpha*dot
    
    movsd   %xmm0, (%rax)       # store back
    
    # k++
    incq    %r10
    cmpq    %r11, %r10
    jle     .L_k_loop
    
    # i++
    incq    %r11
    cmpq    %r12, %r11
    jl      .L_i_loop
    
    # Restore
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
