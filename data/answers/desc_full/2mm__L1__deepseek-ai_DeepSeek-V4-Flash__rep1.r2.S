    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp          # allocate local storage

    # Save arguments
    movq    %rdi, -56(%rbp)     # ni
    movq    %rsi, -64(%rbp)     # nj
    movq    %rdx, -72(%rbp)     # nk
    movq    %rcx, -80(%rbp)     # nl
    movsd   %xmm0, -88(%rbp)    # alpha
    movsd   %xmm1, -96(%rbp)    # beta
    movq    %r8, -104(%rbp)     # tmp
    movq    %r9, -112(%rbp)     # A

    # Load remaining arguments from stack
    movq    16(%rbp), %rax      # B
    movq    %rax, -120(%rbp)    # B
    movq    24(%rbp), %rax      # C
    movq    %rax, -128(%rbp)    # C
    movq    32(%rbp), %rax      # D
    movq    %rax, -136(%rbp)    # D

    # ---- First loop: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----
    movq    -56(%rbp), %r12     # ni
    movq    -64(%rbp), %r13     # nj
    movq    -72(%rbp), %r14     # nk
    movq    -104(%rbp), %r15    # tmp
    movq    -112(%rbp), %rbx    # A
    movq    -120(%rbp), %rcx    # B

    xorl    %r8d, %r8d          # i = 0
.Li_loop1:
    cmpq    %r12, %r8
    jge     .Li_loop1_end
    xorl    %r9d, %r9d          # j = 0
.Lj_loop1:
    cmpq    %r13, %r9
    jge     .Lj_loop1_end
    
    vxorpd  %xmm0, %xmm0, %xmm0 # sum = 0
    xorl    %r10d, %r10d        # k = 0
.Lk_loop1:
    cmpq    %r14, %r10
    jge     .Lk_loop1_end
    
    # A[i][k] = A[i*nk + k]
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    movsd   (%rbx,%rax,8), %xmm1
    
    # B[k][j] = B[k*nj + j]
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%rcx,%rax,8), %xmm2
    
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %r10
    jmp     .Lk_loop1
.Lk_loop1_end:
    
    mulsd   -88(%rbp), %xmm0    # multiply by alpha
    
    # tmp[i][j] = tmp[i*nj + j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   %xmm0, (%r15,%rax,8)
    
    incq    %r9
    jmp     .Lj_loop1
.Lj_loop1_end:
    incq    %r8
    jmp     .Li_loop1
.Li_loop1_end:

    # ---- Second loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----
    movq    -80(%rbp), %r14     # nl
    movq    -128(%rbp), %rcx    # C
    movq    -136(%rbp), %rdx    # D
    # r15 still points to tmp
    # r13 still holds nj

    xorl    %r8d, %r8d          # i = 0
.Li_loop2:
    cmpq    %r12, %r8
    jge     .Li_loop2_end
    xorl    %r9d, %r9d          # j = 0
.Lj_loop2:
    cmpq    %r14, %r9
    jge     .Lj_loop2_end
    
    vxorpd  %xmm0, %xmm0, %xmm0 # sum = 0
    xorl    %r10d, %r10d        # k = 0
.Lk_loop2:
    cmpq    %r13, %r10
    jge     .Lk_loop2_end
    
    # tmp[i][k] = tmp[i*nj + k]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    movsd   (%r15,%rax,8), %xmm1
    
    # C[k][j] = C[k*nl + j]
    movq    %r10, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    movsd   (%rcx,%rax,8), %xmm2
    
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %r10
    jmp     .Lk_loop2
.Lk_loop2_end:
    
    # D[i][j] = D[i*nl + j]
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    movsd   (%rdx,%rax,8), %xmm1
    
    mulsd   -96(%rbp), %xmm1    # beta * D[i][j]
    addsd   %xmm0, %xmm1        # + sum
    
    movsd   %xmm1, (%rdx,%rax,8)
    
    incq    %r9
    jmp     .Lj_loop2
.Lj_loop2_end:
    incq    %r8
    jmp     .Li_loop2
.Li_loop2_end:

    # Epilogue
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
