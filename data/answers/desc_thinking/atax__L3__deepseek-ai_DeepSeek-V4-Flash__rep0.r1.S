    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = x
    
    # Step 1: tmp = A * x
    xorq    %rbx, %rbx        # i = 0 (row index)
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Lrow_done
    
    xorpd   %xmm0, %xmm0     # sum = 0
    xorq    %rbp, %rbp        # j = 0 (column index)
    
    # A row i: address = A + i*n
    movq    %r14, %rax
    movq    %rbx, %rdx
    imulq   %r13, %rdx        # rdx = i * n
    addq    %rdx, %rax        # rax = A + i*n
    
.Lcol_loop:
    cmpq    %r13, %rbp
    jge     .Lcol_done
    
    movsd   (%rax,%rbp,8), %xmm1    # A[i,j]
    movsd   (%r15,%rbp,8), %xmm2    # x[j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rbp
    jmp     .Lcol_loop
    
.Lcol_done:
    movsd   %xmm0, (%r9,%rbx,8)     # tmp[i]
    
    incq    %rbx
    jmp     .Lrow_loop
    
.Lrow_done:

    # Step 2: y = A^T * tmp
    xorq    %rbx, %rbx        # i = 0 (index into y, column of A)
.Ly_loop:
    cmpq    %r13, %rbx
    jge     .Ldone
    
    xorpd   %xmm0, %xmm0     # sum = 0
    xorq    %rbp, %rbp        # j = 0 (row of A)
    
.Lycol_loop:
    cmpq    %r12, %rbp
    jge     .Lycol_done
    
    # A[j,i] = *(A + (j*n + i)*8)
    movq    %r14, %rax
    movq    %rbp, %rdx
    imulq   %r13, %rdx        # rdx = j * n
    addq    %rdx, %rax
    addq    %rbx, %rax        # rax = A + j*n + i
    
    movsd   (%rax), %xmm1     # A[j,i]
    movsd   (%r9,%rbp,8), %xmm2   # tmp[j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rbp
    jmp     .Lycol_loop
    
.Lycol_done:
    movsd   %xmm0, (%r8,%rbx,8)     # y[i]
    
    incq    %rbx
    jmp     .Ly_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    
    .size atax, .-atax
