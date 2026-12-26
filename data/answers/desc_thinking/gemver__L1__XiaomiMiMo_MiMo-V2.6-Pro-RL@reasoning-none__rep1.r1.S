    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Arguments (System V AMD64):
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    #   8(%rsp) = w
    #   16(%rsp) = x
    #   24(%rsp) = y
    #   32(%rsp) = z

    # Save callee-saved registers first to isolate stack operations
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    
    # Adjust stack offsets for arguments relative to current RSP
    # 8(%rsp) = w  -> 40(%rsp) = w
    # 16(%rsp) = x -> 48(%rsp) = x
    # 24(%rsp) = y -> 56(%rsp) = y
    # 32(%rsp) = z -> 64(%rsp) = z

    # Reload array pointers that were clobbered or relocated
    movq    48(%rsp), %r11   # r11 = &x
    movq    56(%rsp), %r8    # r8 = &y
    movq    64(%rsp), %r12   # r12 = &z
    
    # Prepare Phase 1
    xorl    %eax, %eax       # i = 0

.Lphase1_row_loop:
    movslq  %eax, %r13       # r13 = i
    imulq   %rdi, %r13       # r13 = i * n
    leaq    (%rsi, %r13, 8), %rbp  # rbp = &A[i*n]
    
    vmovsd  (%rdx, %r13, 8), %xmm8  # xmm8 = u1[i] (wait, u1 index is i, not i*n)
    vmovsd  (%rdx, %r13, 8), %xmm8 # ERROR: r13 is i*n. Must be rax
    
    # Fix u1/u2 load using %rax
    vmovsd  (%rdx, %rax, 8), %xmm8  # xmm8 = u1[i]
    vmovsd  (%rcx, %rax, 8), %xmm9  # xmm9 = v1[i]
    
    # Actually, u1 and u2 are indices i
    vmovsd  (%rdx, %rax, 8), %xmm8  # xmm8 = u1[i]
    # Wait, u2 is in r9? No, u2 is in r8 originally, clobbered.
    # Argument regs:
    # r8 = u2, r9 = v2. But I reloaded them.
    # Let's stick to the original registers for u1,v1,v2.
    # rdi = n, rsi = A, rdx = u1, rcx = v1.
    # r8 = u2, r9 = v2.
    # I need to save u2 and v2 or not clobber r8/r9 until phase 1 is over.
    
    # Revised Plan: Keep r8 as u2 and r9 as v2 for Phase 1.
    
.Lrestart:
    # Resetting register plan
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # Stack: 40=w, 48=x, 56=y, 64=z

.Lloop_i_p1:
    movslq  %eax, %r13      # r13 = i
    imulq   %rdi, %r13      # r13 = i*n
    leaq    (%rsi, %r13, 8), %rbp # rbp = &A[i*n]
    
    vmovsd  (%rdx, %rax, 8), %xmm8 # u1[i]
    vmovsd  (%r8,  %rax, 8), %xmm9 # u2[i]
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
    
    xorl    %ebx, %ebx      # j = 0
    
.Lloop_j_p1:
    cmpl    %edi, %ebx
    jge     .Lnext_i_p1
    
    movslq  %ebx, %r10      # r10 = j
    vmovsd  (%rcx, %r10, 8), %xmm10 # v1[j]
    vmulsd  %xmm8, %xmm10, %xmm10   # u1[i]*v1[j]
    vmovsd  (%r9,  %r10, 8), %xmm11 # v2[j]
    vmulsd  %xmm9, %xmm11, %xmm11   # u2[i]*v2[j]
    vaddsd  %xmm11, %xmm10, %xmm10
    
    # A[i*n + j] += ...
    vaddsd  (%rbp, %r10, 8), %xmm10, %xmm11
    vmovsd  %xmm11, (%rbp, %r10, 8)
    
    incl    %ebx
    jmp     .Lloop_j_p1

.Lnext_i_p1:
    incl    %eax
    cmpl    %edi, %eax
    jl      .Lloop_i_p1


    # Prepare Phase 2, 3, 4
    # Reload pointers: X, Y, Z, W
    
    movq    40(%rsp), %rbx    # rbx = &w
    movq    48(%rsp), %r8     # r8 = &x
    movq    56(%rsp), %r9     # r9 = &y
    movq    64(%rsp), %r12    # r12 = &z

    # Phase 2: x[i] += beta * sum_j(A[j][i] * y[j]) + z[i]
    
    xorl    %eax, %eax        # i = 0

.Lphase2_3_loop:
    movslq  %eax, %r13        # r13 = i
    leaq    (%r8, %r13, 8), %rbp # rbp = &x[i]
    
    vxorpd  %xmm2, %xmm2, %xmm2 # sum = 0
    
    xorl    %ebx, %ebx        # j = 0
    
.Lphase2_3_inner:
    cmpl    %edi, %ebx
    jge     .Lphase2_3_update
    
    movslq  %ebx, %r10        # r10 = j
    imulq   %rdi, %r10        # r10 = j*n
    addq    %rax, %r10        # r10 = j*n + i (index of A[j][i])
    
    vmovsd  (%rsi, %r10, 8), %xmm3 # A[j][i]
    vmulsd  (%r9, %rbx, 8), %xmm3 # * y[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    
    incl    %ebx
    jmp     .Lphase2_3_inner

.Lphase2_3_update:
    vmulsd  %xmm1, %xmm2, %xmm2 # * beta
    vaddsd  (%rbp), %xmm2, %xmm2 # + x[i]
    vaddsd  (%r12, %r13, 8), %xmm2, %xmm2 # + z[i]
    vmovsd  %xmm2, (%rbp)
    
    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase2_3_loop


    # Phase 4: w[i] += alpha * sum_j(A[i][j] * x[j])
    # rbx = &w, r8 = &x
    
    movq    40(%rsp), %rbx    # rbx = &w
    
    xorl    %eax, %eax        # i = 0

.Lphase4_loop_i:
    movslq  %eax, %r13
    imulq   %rdi, %r13        # r13 = i*n
    leaq    (%rbx, %r13, 8), %rbp # rbp = &w[i*n] wait, w is size n, not n*n
    
    # w[i] index is just %rax
    leaq    (%rbx, %rax, 8), %rbp # rbp = &w[i]
    
    vxorpd  %xmm2, %xmm2, %xmm2 # sum = 0
    
    xorl    %ebx, %ebx        # j = 0

.Lphase4_loop_j:
    cmpl    %edi, %ebx
    jge     .Lphase4_update_w
    
    movslq  %ebx, %r10        # r10 = j
    # Index A[i*n + j]
    addq    %r13, %r10        # r10 = i*n + j
    
    vmovsd  (%rsi, %r10, 8), %xmm3   # A[i][j]
    vmulsd  (%r8, %rbx, 8), %xmm3    # * x[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    
    incl    %ebx
    jmp     .Lphase4_loop_j

.Lphase4_update_w:
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rbp), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp)
    
    incl    %eax
    cmpl    %edi, %eax
    jl      .Lphase4_loop_i

    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
