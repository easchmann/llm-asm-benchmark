    .text
    .globl mm2

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes, stack offsets are:
    # 8(%rsp)  -> B
    # 16(%rsp) -> C
    # 24(%rsp) -> D
    movq    8(%rsp),  %r10    # B
    movq    16(%rsp), %r11    # C
    movq    24(%rsp), %r12    # D

    movq    %rdi, %r13        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r15        # nk
    movq    %rcx, %rbp        # nl

    vmovapd %xmm0, %xmm8      # alpha
    vmovapd %xmm1, %xmm9      # beta

    # Phase 1: tmp = alpha * A * B
    testq   %r13, %r13
    jz      phase2
    testq   %r14, %r14
    jz      phase2
    testq   %r15, %r15
    jz      phase2

    xorl    %ebx, %ebx        # i = 0
phase1_i:
    # A_row = A + i*nk
    movq    %rbx, %rax
    imulq   %r15, %rax        # i*nk
    shlq    $3, %rax
    leaq    (%r9,%rax), %rcx  # A_row

    # tmp_row = tmp + i*nj
    movq    %rbx, %rax
    imulq   %r14, %rax        # i*nj
    shlq    $3, %rax
    leaq    (%r8,%rax), %rdx  # tmp_row

    # zero tmp_row
    xorl    %edi, %edi
    vxorpd  %xmm7, %xmm7, %xmm7
phase1_zero:
    cmpq    %r14, %rdi
    jge     phase1_zero_done
    movsd   %xmm7, (%rdx,%rdi,8)
    incq    %rdi
    jmp     phase1_zero
phase1_zero_done:

    # for k = 0..nk-1
    xorl    %r12d, %r12d      # k = 0
phase1_k:
    cmpq    %r15, %r12
    jge     phase1_i_next

    # a = alpha * A[i*nk + k]
    movsd   (%rcx,%r12,8), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # for j loop
    xorl    %edi, %edi        # j = 0
phase1_j:
    cmpq    %r14, %rdi
    jge     phase1_k_next

    # check if 4 elements remain
    movq    %r14, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      phase1_j_scalar

    # vector path: process 4 j's
    movq    %r12, %rsi
    imulq   %r14, %rsi        # k*nj
    addq    %rdi, %rsi
    leaq    (%r10,%rsi,8), %rsi
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    leaq    (%rdx,%rdi,8), %rsi
    vmovupd (%rsi), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi)

    addq    $4, %rdi
    jmp     phase1_j

phase1_j_scalar:
    movq    %r12, %rsi
    imulq   %r14, %rsi
    addq    %rdi, %rsi
    movsd   (%r10,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   (%rdx,%rdi,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%rdx,%rdi,8)
    incq    %rdi
    jmp     phase1_j

phase1_k_next:
    incq    %r12
    jmp     phase1_k

phase1_i_next:
    incq    %rbx
    cmpq    %r13, %rbx
    jl      phase1_i

phase2:
    # Phase 2: D = beta*D + tmp*C
    testq   %r13, %r13
    jz      done
    testq   %rbp, %rbp
    jz      done
    testq   %r14, %r14
    jz      done

    xorl    %ebx, %ebx        # i = 0
phase2_i:
    # D_row = D + i*nl
    movq    %rbx, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %rcx # D_row

    # tmp_row = tmp + i*nj
    movq    %rbx, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %rdx  # tmp_row

    # for k = 0..nj-1
    xorl    %r15d, %r15d      # k = 0
phase2_k:
    cmpq    %r14, %r15
    jge     phase2_i_next

    # t = tmp[i*nj + k]
    movsd   (%rdx,%r15,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # for j (l) = 0..nl-1
    xorl    %edi, %edi        # l = 0
phase2_l:
    cmpq    %rbp, %rdi
    jge     phase2_k_next

    # check if 4 elements remain
    movq    %rbp, %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      phase2_l_scalar

    # vector path
    movq    %r15, %rsi
    imulq   %rbp, %rsi        # k*nl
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

    addq    $4, %rdi
    jmp     phase2_l

phase2_l_scalar:
    movq    %r15, %rsi
    imulq   %rbp, %rsi
    addq    %rdi, %rsi
    movsd   (%r11,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    leaq    (%rcx,%rdi,8), %rsi
    movsd   (%rsi), %xmm2
    vmulsd  %xmm9, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%rsi)

    incq    %rdi
    jmp     phase2_l

phase2_k_next:
    incq    %r15
    jmp     phase2_k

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
