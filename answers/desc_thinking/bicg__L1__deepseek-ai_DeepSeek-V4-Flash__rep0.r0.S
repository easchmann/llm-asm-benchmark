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
#   stack: r = [rsp+8]

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load r pointer (need to access from stack)
    movq    16(%rbp), %r10    # r

    # Simple scalar loop to zero s (m elements)
    xorl    %eax, %eax
    cmpq    $0, %rdi
    jle     .Ls_zero_done
.Ls_zero_loop:
    movsd   $0.0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Ls_zero_loop
.Ls_zero_done:

    # Outer loop over rows i = 0 .. n-1
    xorl    %r11d, %r11d      # row index i
.Lrow_loop:
    cmpq    %rsi, %r11
    jge     .Ldone

    # row_ptr = A + i*m
    movq    %r11, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %r12    # row_ptr

    # Compute q[i] = sum_j A[i][j]*p[j]
    xorps   %xmm0, %xmm0
    xorl    %eax, %eax
    # Loop over columns j = 0 to m-1
.Lq_col_loop:
    cmpq    %rdi, %rax
    jge     .Lq_done
    movsd   (%r12,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lq_col_loop
.Lq_done:
    movsd   %xmm0, (%r8,%r11,8)    # q[i] = sum

    # Now update s[j] += r[i] * A[i][j] for all j
    # Load r[i]
    movsd   (%r10,%r11,8), %xmm2
    # Broadcast r[i] (for possible vector use)
    # Scalar loop for correctness (can be vectorized later)
    xorl    %eax, %eax
.Ls_update_loop:
    cmpq    %rdi, %rax
    jge     .Ls_update_done
    movsd   (%r12,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%rcx,%rax,8), %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ls_update_loop
.Ls_update_done:

    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    # Restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
