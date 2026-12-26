    .text
    .globl bicg
    .type bicg, @function

bicg:
    # void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    # System V ABI:
    # rdi = m
    # rsi = n
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Set up frame
    movq    %rsp, %rbp
    
    # Load the 7th argument (r) from the stack
    # At function entry, [rsp+8] holds r
    # After push %rbp, rsp decreased by 8, so r is at [rbp+8]
    movq    8(%rbp), %r15
    
    # Now register assignments:
    # r13 = m
    # r14 = n
    # r12 = A
    # rcx = s
    # r8  = q
    # r9  = p
    # r15 = r
    
    movq    %rdi, %r13        # r13 = m
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r12        # r12 = A
    
    # === Compute s = A^T * r ===
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # s has m elements.
    
    # Initialize s to zero
    movq    %rcx, %rax        # rax = s pointer
    xorq    %rdx, %rdx        # j = 0
    testq   %r13, %r13
    jz      .Ls_init_done
.Ls_init_loop:
    movsd   $0.0, (%rax)
    addq    $8, %rax
    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Ls_init_loop
.Ls_init_done:
    
    # Now accumulate: for each row i of A, add A[i*m+j] * r[i] to s[j] for all j
    movq    %rcx, %rax        # rax = s (reset to start)
    movq    %r12, %rbx        # rbx = A row pointer
    xorq    %rdx, %rdx        # i = 0
    testq   %r14, %r14
    jz      .Ls_done
    
.Ls_row_loop:
    # Load r[i]
    movq    %rdx, %rsi        # rsi = i
    salq    $3, %rsi          # rsi = i * 8
    addq    %r15, %rsi        # rsi = &r[i]
    movsd   (%rsi), %xmm0     # xmm0 = r[i]
    
    # Inner loop over j = 0 to m-1
    xorq    %rdi, %rdi        # j = 0
    testq   %r13, %r13
    jz      .Ls_next_row
.Ls_inner_loop:
    # A[i*m + j] is at rbx + j*8
    # s[j] is at rax + j*8
    movsd   8*(%rbx, %rdi, 1), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, 8*(%rax, %rdi, 1)
    incq    %rdi
    cmpq    %r13, %rdi
    jne     .Ls_inner_loop
    
.Ls_next_row:
    # Advance rbx by m*8
    movq    %r13, %rdi
    salq    $3, %rdi
    addq    %rdi, %rbx
    # Increment i
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .Ls_row_loop
    
.Ls_done:
    
    # === Compute q = A * p ===
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # q has n elements.
    
    movq    %r12, %rbx        # rbx = A row pointer
    movq    %r8, %rax         # rax = q pointer
    xorq    %rdx, %rdx        # i = 0
    testq   %r14, %r14
    jz      .Lq_done
    
.Lq_row_loop:
    # Compute dot product of A row i with p
    xorpd   %xmm0, %xmm0      # xmm0 = 0 (accumulator)
    xorq    %rdi, %rdi        # j = 0
    testq   %r13, %r13
    jz      .Lq_next_row
.Lq_inner_loop:
    movsd   8*(%rbx, %rdi, 1), %xmm1
    movsd   8*(%r9, %rdi, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdi
    cmpq    %r13, %rdi
    jne     .Lq_inner_loop
    
    # Store q[i]
    movsd   %xmm0, (%rax)
    
    # Advance rbx by m*8, rax by 8
    movq    %r13, %rdi
    salq    $3, %rdi
    addq    %rdi, %rbx
    addq    $8, %rax
    incq    %rdx
    cmpq    %r14, %rdx
    jne     .Lq_row_loop
    
.Lq_done:
    
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
