    .text
    .globl mm2

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    8(%rsp),  %r10    # B
    movq    16(%rsp), %r11    # C
    movq    24(%rsp), %r12    # D

    movq    %rdi, %r13        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r15        # nk
    movq    %rcx, %rbp        # nl

    vmovapd %xmm0, %xmm8      # alpha
    vmovapd %xmm1, %xmm9      # beta

    # Phase 1
    testq   %r13, %r13
    jz      phase2
    testq   %r14, %r14
    jz      phase2
    testq   %r15, %r15
    jz      phase2

    xorl    %ebx, %ebx
phase1_i:
    movq    %rbx, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %rcx  # A_row

    movq    %rbx, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %rdx  # tmp_row

    # zero tmp_row using xor
    movq    %r14, %rax
    testq   %rax, %rax
    jz      phase1_i_next
    vxorpd  %xmm7, %xmm7, %xmm7
    xorl    %edi, %edi
phase1_zero:
    movsd   %xmm7, (%rdx,%rdi,8)
    incq    %rdi
    cmpq    %r14, %rdi
    jl      phase1_zero

    xorl    %r12d, %r12d      # k
phase1_k:
    movsd   (%rcx,%r12,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %r14, %rax
    xorl    %edi, %edi
phase1_j_vec:
    cmpq    $4, %rax
    jl      phase1_j_scalar

    movq    %r12, %rsi
    imulq   %r14, %rsi
    addq    %rdi, %rsi
    leaq    (%r10,%rsi,8), %rsi
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    leaq    (%rdx,%rdi,8), %rsi
    vmovupd (%rsi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)

    subq    $4, %rax
    addq    $4, %rdi
    jmp     phase1_j_vec

phase1_j_scalar:
    testq   %rax, %rax
    jz      phase1_k_next
phase1_j_scalar_loop:
    movq    %r12, %rsi
    imulq   %r14, %rsi
    addq    %rdi, %rsi
    movsd   (%r10,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   (%rdx,%rdi,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%rdx,%rdi,8)
    incq    %rdi
    decq    %rax
    jnz     phase1_j_scalar_loop

phase1_k_next:
    incq    %r12
    cmpq    %r15, %r12
    jl      phase1_k

phase1_i_next:
    incq    %rbx
    cmpq    %r13, %rbx
    jl      phase1_i

    # Phase 2
phase2:
    testq   %r13, %r13
    jz      done
    testq   %rbp, %rbp
    jz      done
    testq   %r14, %r14
    jz      done

    xorl    %ebx, %ebx
phase2_i:
    movq    %rbx, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rcx  # D_row

    movq    %rbx, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %rdx   # tmp_row

    xorl    %r15d, %r15d       # k (0..nj-1)
phase2_k:
    movsd   (%rdx,%r15,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %rbp, %rax
    xorl    %edi, %edi
phase2_l_vec:
    cmpq    $4, %rax
    jl      phase2_l_scalar

    movq    %r15, %rsi
    imulq   %rbp, %rsi
    addq    %rdi, %rsi
    leaq    (%r11,%rsi,8), %rsi
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    leaq    (%rcx,%rdi,8), %rsi
    vmovupd (%rsi), %ymm2
    vbroadcastsd %xmm9, %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)

    subq    $4, %rax
    addq    $4, %rdi
    jmp     phase2_l_vec

phase2_l_scalar:
    testq   %rax, %rax
    jz      phase2_k_next
phase2_l_scalar_loop:
    # D[i*nl+l] = beta*D[i*nl+l] + t*C[k*nl+l]
    leaq    (%rcx,%rdi,8), %rsi
    movsd   (%rsi), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    movq    %r15, %rsi
    imulq   %rbp, %rsi
    addq    %rdi, %rsi
    movsd   (%r11,%rsi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    leaq    (%rcx,%rdi,8), %rsi
    movsd   %xmm2, (%rsi)
    incq    %rdi
    decq    %rax
    jnz     phase2_l_scalar_loop

phase2_k_next:
    incq    %r15
    cmpq    %r14, %r15
    jl      phase2_k

phase2_i_next:
    incq    %rbx
    cmpq    %r13, %rbx
    jl      phase2_i

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
