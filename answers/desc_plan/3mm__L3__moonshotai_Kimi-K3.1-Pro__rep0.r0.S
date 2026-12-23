    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    # Local slots:
    #   -48(%rbp) = ni
    #   -56(%rbp) = nj
    #   -64(%rbp) = nk
    #   -72(%rbp) = nl
    #   -80(%rbp) = nm
    #   -88(%rbp) = E
    movq    %rdi, -48(%rbp)
    movq    %rsi, -56(%rbp)
    movq    %rdx, -64(%rbp)
    movq    %rcx, -72(%rbp)
    movq    %r8,  -80(%rbp)
    movq    %r9,  -88(%rbp)

    # ------------------------------------------------------------------
    # Pass 1: E = A * B
    # M = ni, N = nj, P = nk
    # ------------------------------------------------------------------
    movq    -48(%rbp), %rdi         # rows remaining
    movq    -56(%rbp), %r14         # N = nj
    movq    -64(%rbp), %r15         # P = nk
    movq    16(%rbp), %r12          # current A row
    movq    24(%rbp), %r13          # B base
    movq    -88(%rbp), %rbx         # current E row
    leaq    (,%r14,8), %rsi         # 8*N
    leaq    (,%r15,8), %r10         # 8*P
    movq    %r14, %r9
    andq    $-4, %r9
    shlq    $3, %r9                 # byte offset of scalar tail

.Lp1_row:
    movq    %r13, %r8               # B row 0
    vbroadcastsd (%r12), %ymm0      # A[i,0]
    xorl    %ecx, %ecx

.Lp1_init_vec:
    cmpq    %r9, %rcx
    jae     .Lp1_init_tail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%rcx)
    addq    $32, %rcx
    jmp     .Lp1_init_vec

.Lp1_init_tail:
    cmpq    %rsi, %rcx
    jae     .Lp1_init_done
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%rbx,%rcx)
    addq    $8, %rcx
    jmp     .Lp1_init_tail

.Lp1_init_done:
    cmpq    $1, %r15
    je      .Lp1_row_done

    leaq    8(%r12), %r11           # &A[i,1]
    leaq    (%r13,%rsi), %r8        # B row 1
    movl    $1, %edx                # k = 1

.Lp1_k:
    vbroadcastsd (%r11), %ymm0
    xorl    %ecx, %ecx

.Lp1_acc_vec:
    cmpq    %r9, %rcx
    jae     .Lp1_acc_tail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%rbx,%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx)
    addq    $32, %rcx
    jmp     .Lp1_acc_vec

.Lp1_acc_tail:
    cmpq    %rsi, %rcx
    jae     .Lp1_k_done
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%rbx,%rcx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rcx)
    addq    $8, %rcx
    jmp     .Lp1_acc_tail

.Lp1_k_done:
    addq    $8, %r11
    addq    %rsi, %r8
    incq    %rdx
    cmpq    %r15, %rdx
    jb      .Lp1_k

.Lp1_row_done:
    addq    %r10, %r12
    addq    %rsi, %rbx
    decq    %rdi
    jnz     .Lp1_row

    # ------------------------------------------------------------------
    # Pass 2: F = C * D
    # M = nj, N = nl, P = nm
    # ------------------------------------------------------------------
    movq    -56(%rbp), %rdi         # rows remaining
    movq    -72(%rbp), %r14         # N = nl
    movq    -80(%rbp), %r15         # P = nm
    movq    40(%rbp), %r12          # current C row
    movq    48(%rbp), %r13          # D base
    movq    32(%rbp), %rbx          # current F row
    leaq    (,%r14,8), %rsi         # 8*N
    leaq    (,%r15,8), %r10         # 8*P
    movq    %r14, %r9
    andq    $-4, %r9
    shlq    $3, %r9

.Lp2_row:
    movq    %r13, %r8               # D row 0
    vbroadcastsd (%r12), %ymm0      # C[i,0]
    xorl    %ecx, %ecx

.Lp2_init_vec:
    cmpq    %r9, %rcx
    jae     .Lp2_init_tail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%rcx)
    addq    $32, %rcx
    jmp     .Lp2_init_vec

.Lp2_init_tail:
    cmpq    %rsi, %rcx
    jae     .Lp2_init_done
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%rbx,%rcx)
    addq    $8, %rcx
    jmp     .Lp2_init_tail

.Lp2_init_done:
    cmpq    $1, %r15
    je      .Lp2_row_done

    leaq    8(%r12), %r11           # &C[i,1]
    leaq    (%r13,%rsi), %r8        # D row 1
    movl    $1, %edx

.Lp2_k:
    vbroadcastsd (%r11), %ymm0
    xorl    %ecx, %ecx

.Lp2_acc_vec:
    cmpq    %r9, %rcx
    jae     .Lp2_acc_tail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%rbx,%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx)
    addq    $32, %rcx
    jmp     .Lp2_acc_vec

.Lp2_acc_tail:
    cmpq    %rsi, %rcx
    jae     .Lp2_k_done
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%rbx,%rcx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rcx)
    addq    $8, %rcx
    jmp     .Lp2_acc_tail

.Lp2_k_done:
    addq    $8, %r11
    addq    %rsi, %r8
    incq    %rdx
    cmpq    %r15, %rdx
    jb      .Lp2_k

.Lp2_row_done:
    addq    %r10, %r12
    addq    %rsi, %rbx
    decq    %rdi
    jnz     .Lp2_row

    # ------------------------------------------------------------------
    # Pass 3: G = E * F
    # M = ni, N = nl, P = nj
    # ------------------------------------------------------------------
    movq    -48(%rbp), %rdi         # rows remaining
    movq    -72(%rbp), %r14         # N = nl
    movq    -56(%rbp), %r15         # P = nj
    movq    -88(%rbp), %r12         # current E row
    movq    32(%rbp), %r13          # F base
    movq    56(%rbp), %rbx          # current G row
    leaq    (,%r14,8), %rsi         # 8*N
    leaq    (,%r15,8), %r10         # 8*P
    movq    %r14, %r9
    andq    $-4, %r9
    shlq    $3, %r9

.Lp3_row:
    movq    %r13, %r8               # F row 0
    vbroadcastsd (%r12), %ymm0      # E[i,0]
    xorl    %ecx, %ecx

.Lp3_init_vec:
    cmpq    %r9, %rcx
    jae     .Lp3_init_tail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%rcx)
    addq    $32, %rcx
    jmp     .Lp3_init_vec

.Lp3_init_tail:
    cmpq    %rsi, %rcx
    jae     .Lp3_init_done
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%rbx,%rcx)
    addq    $8, %rcx
    jmp     .Lp3_init_tail

.Lp3_init_done:
    cmpq    $1, %r15
    je      .Lp3_row_done

    leaq    8(%r12), %r11           # &E[i,1]
    leaq    (%r13,%rsi), %r8        # F row 1
    movl    $1, %edx

.Lp3_k:
    vbroadcastsd (%r11), %ymm0
    xorl    %ecx, %ecx

.Lp3_acc_vec:
    cmpq    %r9, %rcx
    jae     .Lp3_acc_tail
    vmovupd (%r8,%rcx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm1
    vmovupd (%rbx,%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx)
    addq    $32, %rcx
    jmp     .Lp3_acc_vec

.Lp3_acc_tail:
    cmpq    %rsi, %rcx
    jae     .Lp3_k_done
    vmovsd  (%r8,%rcx), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%rbx,%rcx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rcx)
    addq    $8, %rcx
    jmp     .Lp3_acc_tail

.Lp3_k_done:
    addq    $8, %r11
    addq    %rsi, %r8
    incq    %rdx
    cmpq    %r15, %rdx
    jb      .Lp3_k

.Lp3_row_done:
    addq    %r10, %r12
    addq    %rsi, %rbx
    decq    %rdi
    jnz     .Lp3_row

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
