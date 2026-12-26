    .text
    .globl gemver
    .type gemver, @function

    # void gemver(long n, double alpha, double beta, double *A,
    #             const double *u1, const double *v1, const double *u2,
    #             const double *v2, double *w, double *x,
    #             const double *y, const double *z)
    #
    # System V calling convention:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # [rsp+8]  = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments that might be clobbered
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # We need to keep these, and also get w, x, y, z from stack
    
    # At this point, rsp has been adjusted by 8 (push rbp) + 7*8 = 64 bytes
    # Original rsp was rbp - 8 (after push rbp, rsp = old_rsp - 8, rbp = old_rsp)
    # Wait, let's trace carefully:
    # Entry: rsp points to return address. rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # [rsp]=ret, [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # After push rbp: rsp = old_rsp-8, [rbp] = old_rbp (but we haven't set rbp yet in my code)
    
    # Let me restart the stack setup more carefully.
    
    # I already did: push rbp; mov rsp, rbp; then pushed 7 more regs.
    # So rsp = entry_rsp - 8 (for rbp push) - 7*8 = entry_rsp - 64
    # rbp = entry_rsp
    # So [rbp] = return address
    # [rbp+8] = w
    # [rbp+16] = x
    # [rbp+24] = y
    # [rbp+32] = z
    
    # Save n, A, u1, v1, u2, v2 to safe registers or stack
    # Use r12-r15, rbx for some, and stack for others
    movq    %rdi, -8(%rbp)     # n
    movq    %rsi, -16(%rbp)    # A
    movq    %rdx, -24(%rbp)    # u1
    movq    %rcx, -32(%rbp)    # v1
    movq    %r8,  -40(%rbp)    # u2
    movq    %r9,  -48(%rbp)    # v2
    
    # Load w, x, y, z
    movq    8(%rbp),  %r10     # r10 = w
    movq    16(%rbp), %r11     # r11 = x
    movq    24(%rbp), %r12     # r12 = y
    movq    32(%rbp), %r13     # r13 = z
    
    # Now: r10=w, r11=x, r12=y, r13=z
    # xmm0 = alpha, xmm1 = beta
    # n at -8(%rbp), A at -16(%rbp), u1 at -24(%rbp), v1 at -32(%rbp), u2 at -40(%rbp), v2 at -48(%rbp)
    
    # =========================================
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # =========================================
    # For i = 0 to n-1:
    #   u1_i = u1[i], u2_i = u2[i]
    #   For j = 0 to n-1:
    #     A[i*n+j] += u1_i*v1[j] + u2_i*v2[j]
    
    movq    -8(%rbp), %r14     # r14 = n
    movq    -16(%rbp), %rsi    # rsi = A
    movq    -24(%rbp), %rdx    # rdx = u1
    movq    -32(%rbp), %rcx    # rcx = v1
    movq    -40(%rbp), %r8     # r8 = u2
    movq    -48(%rbp), %r9     # r9 = v2
    
    xorl    %ebx, %ebx         # i = 0
.Lstep1_i:
    cmpq    %r14, %rbx
    jge     .Lstep1_done
    
    # Load u1[i] and u2[i]
    movsd   (%rdx,%rbx,8), %xmm2    # xmm2 = u1[i]
    movsd   (%r8,%rbx,8),  %xmm3    # xmm3 = u2[i]
    
    # Compute row pointer: A + i*n*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%rsi,%rax,8), %rax     # rax = pointer to A[i][0]
    
    xorl    %r15d, %r15d            # j = 0
.Lstep1_j:
    cmpq    %r14, %r15
    jge     .Lstep1_next_i
    
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movsd   (%rcx,%r15,8), %xmm4    # xmm4 = v1[j]
    mulsd   %xmm2, %xmm4             # xmm4 = u1[i]*v1[j]
    movsd   (%r9,%r15,8), %xmm5     # xmm5 = v2[j]
    mulsd   %xmm3, %xmm5             # xmm5 = u2[i]*v2[j]
    addsd   %xmm5, %xmm4             # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
    addsd   %xmm4, (%rax,%r15,8)     # A[i*n+j] += xmm4
    incq    %r15
    jmp     .Lstep1_j
.Lstep1_next_i:
    incq    %rbx
    jmp     .Lstep1_i
.Lstep1_done:
    
    # =========================================
    # Step 2: x = x + beta * A^T * y + z
    # =========================================
    # For i = 0 to n-1:
    #   x[i] += beta * (sum_{j=0}^{n-1} A[j][i] * y[j]) + z[i]
    
    xorl    %ebx, %ebx             # i = 0
.Lstep2_i:
    cmpq    %r14, %rbx
    jge     .Lstep2_done
    
    # Compute sum = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    pxor    %xmm4, %xmm4             # accumulator = 0
    xorl    %r15d, %r15d             # j = 0
.Lstep2_j:
    cmpq    %r14, %r15
    jge     .Lstep2_next_i
    
    # Compute index: j*n + i
    movq    %r14, %rax
    imulq   %r15, %rax               # rax = j*n
    addq    %rbx, %rax               # rax = j*n + i
    # Load A[j*n + i]
    movsd   (%rsi,%rax,8), %xmm5     # xmm5 = A[j*n + i]
    # Load y[j]
    movsd   (%r12,%r15,8), %xmm6     # xmm6 = y[j]
    mulsd   %xmm6, %xmm5             # xmm5 = A[j*n+i] * y[j]
    addsd   %xmm5, %xmm4             # accumulator += xmm5
    incq    %r15
    jmp     .Lstep2_j
.Lstep2_next_i:
    # x[i] += beta * accumulator + z[i]
    mulsd   %xmm1, %xmm4             # xmm4 = beta * accumulator
    movsd   (%r11,%rbx,8), %xmm5     # xmm5 = x[i]
    addsd   %xmm4, %xmm5             # xmm5 = x[i] + beta*acc
    movsd   (%r13,%rbx,8), %xmm6     # xmm6 = z[i]
    addsd   %xmm6, %xmm5             # xmm5 = x[i] + beta*acc + z[i]
    movsd   %xmm5, (%r11,%rbx,8)     # x[i] = xmm5
    incq    %rbx
    jmp     .Lstep2_i
.Lstep2_done:
    
    # =========================================
    # Step 3: w = w + alpha * A * x
    # =========================================
    # For i = 0 to n-1:
    #   w[i] += alpha * (sum_{j=0}^{n-1} A[i][j] * x[j])
    
    xorl    %ebx, %ebx             # i = 0
.Lstep3_i:
    cmpq    %r14, %rbx
    jge     .Lstep3_done
    
    # Compute row pointer: A + i*n*8
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%rsi,%rax,8), %rax    # rax = pointer to A[i][0]
    
    # Compute sum = sum_{j=0}^{n-1} A[i][j] * x[j]
    pxor    %xmm4, %xmm4             # accumulator = 0
    xorl    %r15d, %r15d             # j = 0
.Lstep3_j:
    cmpq    %r14, %r15
    jge     .Lstep3_next_i
    
    # A[i][j] = *(rax + j*8)
    movsd   (%rax,%r15,8), %xmm5     # xmm5 = A[i][j]
    movsd   (%r11,%r15,8), %xmm6     # xmm6 = x[j]
    mulsd   %xmm6, %xmm5             # xmm5 = A[i][j] * x[j]
    addsd   %xmm5, %xmm4             # accumulator += xmm5
    incq    %r15
    jmp     .Lstep3_j
.Lstep3_next_i:
    # w[i] += alpha * accumulator
    mulsd   %xmm0, %xmm4             # xmm4 = alpha * accumulator
    movsd   (%r10,%rbx,8), %xmm5     # xmm5 = w[i]
    addsd   %xmm4, %xmm5             # xmm5 = w[i] + alpha*acc
    movsd   %xmm5, (%r10,%rbx,8)     # w[i] = xmm5
    incq    %rbx
    jmp     .Lstep3_i
.Lstep3_done:
    
    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
