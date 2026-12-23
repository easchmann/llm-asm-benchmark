    .text
    .globl mm2
    .type mm2, @function
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp
    movq    %rcx, (%rsp)            # save nl
    movq    64(%rsp), %r10          # B
    movq    72(%rsp), %r11          # C

    vbroadcastsd %xmm0, %ymm14      # alpha
    vbroadcastsd %xmm1, %ymm15      # beta

    movq    %rsi, %rbx
    andq    $-4, %rbx               # nj & ~3

# ---------------- Phase 1: tmp = alpha * A * B ----------------
    xorq    %r12, %r12              # i
.L1i:
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r13      # tmp row
    movq    %r12, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r14      # A row

    # zero tmp row
    xorq    %rax, %rax
.L1z:
    movq    $0, (%r13,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L1z

    xorq    %r15, %r15              # k
    movq    %r10, %rbp              # B row k
.L1k:
    vbroadcastsd (%r14,%r15,8), %ymm1
    xorq    %rax, %rax
.L1v:
    cmpq    %rbx, %rax
    jge     .L1t
    vmulpd  (%rbp,%rax,8), %ymm1, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1v
.L1t:
    cmpq    %rsi, %rax
    jge     .L1kn
    vmulsd  (%rbp,%rax,8), %xmm1, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L1t
.L1kn:
    leaq    (%rbp,%rsi,8), %rbp
    incq    %r15
    cmpq    %rdx, %r15
    jl      .L1k

    # scale by alpha
    xorq    %rax, %rax
.L1sv:
    cmpq    %rbx, %rax
    jge     .L1st
    vmulpd  (%r13,%rax,8), %ymm14, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1sv
.L1st:
    cmpq    %rsi, %rax
    jge     .L1in
    vmulsd  (%r13,%rax,8), %xmm14, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L1st
.L1in:
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L1i

# ---------------- Phase 2: D = beta*D + tmp * C ----------------
    movq    (%rsp), %rcx            # nl
    movq    80(%rsp), %rbx          # D
    movq    %rcx, %r10
    andq    $-4, %r10               # nl & ~3

    xorq    %r12, %r12              # i
.L2i:
    movq    %r12, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r13      # tmp row
    movq    %r12, %rax
    imulq   %rcx, %rax
    leaq    (%rbx,%rax,8), %r14     # D row

    # scale D row by beta
    xorq    %rax, %rax
.L2sv:
    cmpq    %r10, %rax
    jge     .L2st
    vmulpd  (%r14,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2sv
.L2st:
    cmpq    %rcx, %rax
    jge     .L2kb
    vmulsd  (%r14,%rax,8), %xmm15, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    incq    %rax
    jmp     .L2st
.L2kb:
    xorq    %r15, %r15              # k
    movq    %r11, %rbp              # C row k
.L2k:
    vbroadcastsd (%r13,%r15,8), %ymm1
    xorq    %rax, %rax
.L2v:
    cmpq    %r10, %rax
    jge     .L2t
    vmulpd  (%rbp,%rax,8), %ymm1, %ymm2
    vaddpd  (%r14,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .L2v
.L2t:
    cmpq    %rcx, %rax
    jge     .L2kn
    vmulsd  (%rbp,%rax,8), %xmm1, %xmm2
    vaddsd  (%r14,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    incq    %rax
    jmp     .L2t
.L2kn:
    leaq    (%rbp,%rcx,8), %rbp
    incq    %r15
    cmpq    %rsi, %r15
    jl      .L2k

    incq    %r12
    cmpq    %rdi, %r12
    jl      .L2i

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
