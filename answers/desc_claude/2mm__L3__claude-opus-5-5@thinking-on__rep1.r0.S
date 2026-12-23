    .text
    .globl mm2
    .type mm2, @function
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq  56(%rsp), %r10        # B
    movq  %rsi, %r11
    andq  $-4, %r11             # nj & ~3
    movq  %r8, %rbx             # tmp row
    movq  %r9, %r14             # A row
    xorq  %r13, %r13            # i
    vxorpd %ymm4, %ymm4, %ymm4
.L1_i:
    # zero tmp row
    xorl  %eax, %eax
    testq %r11, %r11
    jz    .L1_zt
.L1_zv:
    vmovupd %ymm4, (%rbx,%rax,8)
    addq  $4, %rax
    cmpq  %r11, %rax
    jb    .L1_zv
.L1_zt:
    cmpq  %rsi, %rax
    jae   .L1_zd
    vmovsd %xmm4, (%rbx,%rax,8)
    incq  %rax
    jmp   .L1_zt
.L1_zd:
    movq  %r10, %rbp            # B row
    xorq  %r15, %r15            # k
.L1_k:
    vmovsd (%r14,%r15,8), %xmm2
    vmulsd %xmm2, %xmm0, %xmm2  # alpha*A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xorl  %eax, %eax
    testq %r11, %r11
    jz    .L1_t
.L1_v:
    vmovupd (%rbp,%rax,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd (%rbx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)
    addq  $4, %rax
    cmpq  %r11, %rax
    jb    .L1_v
.L1_t:
    cmpq  %rsi, %rax
    jae   .L1_kd
    vmovsd (%rbp,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm3
    vaddsd (%rbx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rax,8)
    incq  %rax
    jmp   .L1_t
.L1_kd:
    leaq  (%rbp,%rsi,8), %rbp
    incq  %r15
    cmpq  %rdx, %r15
    jb    .L1_k
    leaq  (%rbx,%rsi,8), %rbx
    leaq  (%r14,%rdx,8), %r14
    incq  %r13
    cmpq  %rdi, %r13
    jb    .L1_i

    # ---------------- Phase 2: D = beta*D + tmp*C ----------------
    movq  64(%rsp), %r10        # C
    movq  72(%rsp), %r9         # D
    movq  %rcx, %r11
    andq  $-4, %r11             # nl & ~3
    vbroadcastsd %xmm1, %ymm1
    movq  %r9, %rbx             # D row
    movq  %r8, %r14             # tmp row
    xorq  %r13, %r13
.L2_i:
    # scale D row by beta
    xorl  %eax, %eax
    testq %r11, %r11
    jz    .L2_st
.L2_sv:
    vmovupd (%rbx,%rax,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)
    addq  $4, %rax
    cmpq  %r11, %rax
    jb    .L2_sv
.L2_st:
    cmpq  %rcx, %rax
    jae   .L2_sd
    vmovsd (%rbx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rax,8)
    incq  %rax
    jmp   .L2_st
.L2_sd:
    movq  %r10, %rbp            # C row
    xorq  %r15, %r15            # k over nj
.L2_k:
    vbroadcastsd (%r14,%r15,8), %ymm2
    xorl  %eax, %eax
    testq %r11, %r11
    jz    .L2_t
.L2_v:
    vmovupd (%rbp,%rax,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd (%rbx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)
    addq  $4, %rax
    cmpq  %r11, %rax
    jb    .L2_v
.L2_t:
    cmpq  %rcx, %rax
    jae   .L2_kd
    vmovsd (%rbp,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm3
    vaddsd (%rbx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rbx,%rax,8)
    incq  %rax
    jmp   .L2_t
.L2_kd:
    leaq  (%rbp,%rcx,8), %rbp
    incq  %r15
    cmpq  %rsi, %r15
    jb    .L2_k
    leaq  (%rbx,%rcx,8), %rbx
    leaq  (%r14,%rsi,8), %r14
    incq  %r13
    cmpq  %rdi, %r13
    jb    .L2_i

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
