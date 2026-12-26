    .text
    .globl mm3
    .type mm3, @function
    .p2align 4
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # Preserve the dimensions and E.  Stack arguments are now:
    #   16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F
    #   40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8, %rbx               # nm
    movq    %r9, -48(%rbp)          # E

    vxorpd  %ymm3, %ymm3, %ymm3     # zero vector

    # ------------------------------------------------------------------
    # Phase 1: E = A * B
    # ------------------------------------------------------------------
    movq    %r14, %r8
    shlq    $3, %r8                 # A row stride = 8*nk
    movq    %r13, %r9
    shlq    $3, %r9                 # B/E row stride = 8*nj

    movq    %r13, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    movq    %rcx, -56(%rbp)         # vector limit = 32*floor(nj/4)

    movq    16(%rbp), %rdi          # current A row
    movq    -48(%rbp), %rsi         # current E row
    movq    %r12, %r10              # ni outer iterations

.Lp1_outer:
    xorl    %ecx, %ecx

.Lp1_zero_vector:
    cmpq    -56(%rbp), %rcx
    jae     .Lp1_zero_tail
    vmovupd %ymm3, (%rsi,%rcx)
    addq    $32, %rcx
    jmp     .Lp1_zero_vector

.Lp1_zero_tail:
    cmpq    %r9, %rcx
    jae     .Lp1_zero_done
    vmovsd  %xmm3, (%rsi,%rcx)
    addq    $8, %rcx
    jmp     .Lp1_zero_tail

.Lp1_zero_done:
    movq    %rdi, %rax              # current A coefficient
    movq    24(%rbp), %rdx          # B row zero
    movq    %r14, %r11              # nk reduction iterations

.Lp1_reduction:
    vbroadcastsd (%rax), %ymm0
    xorl    %ecx, %ecx

.Lp1_acc_vector:
    cmpq    -56(%rbp), %rcx
    jae     .Lp1_acc_tail
    vmovupd (%rdx,%rcx), %ymm1
    vmovupd (%rsi,%rcx), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx)
    addq    $32, %rcx
    jmp     .Lp1_acc_vector

.Lp1_acc_tail:
    cmpq    %r9, %rcx
    jae     .Lp1_acc_done
    vmovsd  (%rdx,%rcx), %xmm1
    vmovsd  (%rsi,%rcx), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx)
    addq    $8, %rcx
    jmp     .Lp1_acc_tail

.Lp1_acc_done:
    addq    $8, %rax
    addq    %r9, %rdx               # next B row
    decq    %r11
    jnz     .Lp1_reduction

    addq    %r8, %rdi               # next A row
    addq    %r9, %rsi               # next E row
    decq    %r10
    jnz     .Lp1_outer

    # ------------------------------------------------------------------
    # Phase 2: F = C * D
    # ------------------------------------------------------------------
    movq    %rbx, %r8
    shlq    $3, %r8                 # C row stride = 8*nm
    movq    %r15, %r9
    shlq    $3, %r9                 # D/F row stride = 8*nl

    movq    %r15, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    movq    %rcx, -56(%rbp)         # vector limit = 32*floor(nl/4)

    movq    40(%rbp), %rdi          # current C row
    movq    32(%rbp), %rsi          # current F row
    movq    %r13, %r10              # nj outer iterations

.Lp2_outer:
    xorl    %ecx, %ecx

.Lp2_zero_vector:
    cmpq    -56(%rbp), %rcx
    jae     .Lp2_zero_tail
    vmovupd %ymm3, (%rsi,%rcx)
    addq    $32, %rcx
    jmp     .Lp2_zero_vector

.Lp2_zero_tail:
    cmpq    %r9, %rcx
    jae     .Lp2_zero_done
    vmovsd  %xmm3, (%rsi,%rcx)
    addq    $8, %rcx
    jmp     .Lp2_zero_tail

.Lp2_zero_done:
    movq    %rdi, %rax              # current C coefficient
    movq    48(%rbp), %rdx          # D row zero
    movq    %rbx, %r11              # nm reduction iterations

.Lp2_reduction:
    vbroadcastsd (%rax), %ymm0
    xorl    %ecx, %ecx

.Lp2_acc_vector:
    cmpq    -56(%rbp), %rcx
    jae     .Lp2_acc_tail
    vmovupd (%rdx,%rcx), %ymm1
    vmovupd (%rsi,%rcx), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx)
    addq    $32, %rcx
    jmp     .Lp2_acc_vector

.Lp2_acc_tail:
    cmpq    %r9, %rcx
    jae     .Lp2_acc_done
    vmovsd  (%rdx,%rcx), %xmm1
    vmovsd  (%rsi,%rcx), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx)
    addq    $8, %rcx
    jmp     .Lp2_acc_tail

.Lp2_acc_done:
    addq    $8, %rax
    addq    %r9, %rdx               # next D row
    decq    %r11
    jnz     .Lp2_reduction

    addq    %r8, %rdi               # next C row
    addq    %r9, %rsi               # next F row
    decq    %r10
    jnz     .Lp2_outer

    # ------------------------------------------------------------------
    # Phase 3: G = E * F
    # ------------------------------------------------------------------
    movq    %r13, %r8
    shlq    $3, %r8                 # E row stride = 8*nj
    movq    %r15, %r9
    shlq    $3, %r9                 # F/G row stride = 8*nl

    movq    %r15, %rcx
    andq    $-4, %rcx
    shlq    $3, %rcx
    movq    %rcx, -56(%rbp)         # vector limit = 32*floor(nl/4)

    movq    -48(%rbp), %rdi         # current E row
    movq    56(%rbp), %rsi          # current G row
    movq    %r12, %r10              # ni outer iterations

.Lp3_outer:
    xorl    %ecx, %ecx

.Lp3_zero_vector:
    cmpq    -56(%rbp), %rcx
    jae     .Lp3_zero_tail
    vmovupd %ymm3, (%rsi,%rcx)
    addq    $32, %rcx
    jmp     .Lp3_zero_vector

.Lp3_zero_tail:
    cmpq    %r9, %rcx
    jae     .Lp3_zero_done
    vmovsd  %xmm3, (%rsi,%rcx)
    addq    $8, %rcx
    jmp     .Lp3_zero_tail

.Lp3_zero_done:
    movq    %rdi, %rax              # current E coefficient
    movq    32(%rbp), %rdx          # F row zero
    movq    %r13, %r11              # nj reduction iterations

.Lp3_reduction:
    vbroadcastsd (%rax), %ymm0
    xorl    %ecx, %ecx

.Lp3_acc_vector:
    cmpq    -56(%rbp), %rcx
    jae     .Lp3_acc_tail
    vmovupd (%rdx,%rcx), %ymm1
    vmovupd (%rsi,%rcx), %ymm2
    vmulpd  %ymm1, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx)
    addq    $32, %rcx
    jmp     .Lp3_acc_vector

.Lp3_acc_tail:
    cmpq    %r9, %rcx
    jae     .Lp3_acc_done
    vmovsd  (%rdx,%rcx), %xmm1
    vmovsd  (%rsi,%rcx), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx)
    addq    $8, %rcx
    jmp     .Lp3_acc_tail

.Lp3_acc_done:
    addq    $8, %rax
    addq    %r9, %rdx               # next F row
    decq    %r11
    jnz     .Lp3_reduction

    addq    %r8, %rdi               # next E row
    addq    %r9, %rsi               # next G row
    decq    %r10
    jnz     .Lp3_outer

    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
