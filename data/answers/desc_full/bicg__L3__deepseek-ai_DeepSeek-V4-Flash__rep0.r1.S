    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: r (at 8(%rsp) after return address)

bicg:
    # Save callee-saved registers we use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    
    # Save arguments to stack (after pushes, rsp points to saved rbp)
    # Layout: [rbp][r15][r14][r13][r12][rbx] ... 
    # We'll use rbp as frame pointer
    movq  %rsp, %rbp
    # Now rbp points to saved rbp, and:
    # 0(%rbp) = saved rbp
    # 8(%rbp) = saved r15
    # 16(%rbp) = saved r14
    # 24(%rbp) = saved r13
    # 32(%rbp) = saved r12
    # 40(%rbp) = saved rbx
    # 48(%rbp) = return address
    # 56(%rbp) = r (first stack argument)
    
    # Save arguments to stack
    movq  %rdi, -8(%rbp)   # m
    movq  %rsi, -16(%rbp)  # n
    movq  %rdx, -24(%rbp)  # A
    movq  %rcx, -32(%rbp)  # s
    movq  %r8,  -40(%rbp)  # q
    movq  %r9,  -48(%rbp)  # p
    movq  56(%rbp), %rax   # r (first stack arg)
    movq  %rax, -56(%rbp)  # r
    
    # Compute s = A^T * r  (s is m elements)
    # For each i in [0, m):
    #   s[i] = sum_{j=0}^{n-1} A[j*m + i] * r[j]
    
    movq  -8(%rbp), %rcx   # m
    xorq  %r12, %r12       # i = 0 (use r12, will restore later)
    
.Ls_loop:
    cmpq  %rcx, %r12
    jge   .Ls_done
    
    # Initialize sum = 0
    xorpd %xmm0, %xmm0
    
    # j = 0
    movq  -16(%rbp), %r13  # n
    xorq  %r14, %r14       # j = 0
    
.Ls_inner:
    cmpq  %r13, %r14
    jge   .Ls_inner_done
    
    # Compute index = j*m + i
    movq  -8(%rbp), %rax   # m
    imulq %r14, %rax       # j*m
    addq  %r12, %rax       # j*m + i
    
    # Load A[j*m + i]
    movq  -24(%rbp), %rbx  # A
    movsd (%rbx,%rax,8), %xmm1
    
    # Load r[j]
    movq  -56(%rbp), %rdx  # r
    movsd (%rdx,%r14,8), %xmm2
    
    # sum += A * r
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq  %r14
    jmp   .Ls_inner
    
.Ls_inner_done:
    # Store s[i]
    movq  -32(%rbp), %rax  # s
    movsd %xmm0, (%rax,%r12,8)
    
    incq  %r12
    jmp   .Ls_loop
    
.Ls_done:

    # Compute q = A * p  (q is n elements)
    # For each i in [0, n):
    #   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    
    movq  -16(%rbp), %rcx  # n
    xorq  %r12, %r12       # i = 0
    
.Lq_loop:
    cmpq  %rcx, %r12
    jge   .Lq_done
    
    # Initialize sum = 0
    xorpd %xmm0, %xmm0
    
    # j = 0
    movq  -8(%rbp), %r13   # m
    xorq  %r14, %r14       # j = 0
    
.Lq_inner:
    cmpq  %r13, %r14
    jge   .Lq_inner_done
    
    # Compute index = i*m + j
    movq  -8(%rbp), %rax   # m
    imulq %r12, %rax       # i*m
    addq  %r14, %rax       # i*m + j
    
    # Load A[i*m + j]
    movq  -24(%rbp), %rbx  # A
    movsd (%rbx,%rax,8), %xmm1
    
    # Load p[j]
    movq  -48(%rbp), %rdx  # p
    movsd (%rdx,%r14,8), %xmm2
    
    # sum += A * p
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq  %r14
    jmp   .Lq_inner
    
.Lq_inner_done:
    # Store q[i]
    movq  -40(%rbp), %rax  # q
    movsd %xmm0, (%rax,%r12,8)
    
    incq  %r12
    jmp   .Lq_loop
    
.Lq_done:

    # Restore callee-saved registers
    movq  %rbp, %rsp
    popq  %rbp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
.size bicg, .-bicg
