    .text
    .globl mm2
    .type mm2, @function
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
# r8=tmp, r9=A, stack: B, C, D
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %rbx          # D
    vbroadcastsd %xmm1, %ymm15      # beta broadcast

    # ---------- Phase 1: tmp = alpha*A*B ----------
    movq    %rsi, %r14
    subq    $4, %r14                # nj-4
    xorq    %r12, %r12              # i
    movq    %r8, %r13               # tmp row
.L1i:
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax
.L1zv:
    cmpq    %r14, %rax
    jg      .L1zs
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1zv
.L1zs:
    cmpq    %rsi, %rax
    jge     .L1zend
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .L1zs
.L1zend:
    xorq    %r15, %r15              # k
    movq    %r10, %rbp              # B row
.L1k:
    vmovsd  (%r9,%r15,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2     # alpha*A[i,k]
    vbroadcastsd %xmm2, %ymm2
    xorq    %rax, %rax
.L1v:
    cmpq    %r14, %rax
    jg      .L1s
    vmulpd  (%rbp,%rax,8), %ymm2, %ymm4
    vaddpd  (%r13,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1v
.L1s:
    cmpq    %rsi, %rax
    jge     .L1kend
    vmulsd  (%rbp,%rax,8), %xmm2, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .L1s
.L1kend:
    leaq    (%rbp,%rsi,8), %rbp
    incq    %r15
    cmpq    %rdx, %r15
    jl      .L1k
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r9,%rdx,8), %r9
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L1i

    # ---------- Phase 2: D = beta*D + tmp*C ----------
    movq    %rcx, %r14
    subq    $4, %r14                # nl-4
    xorq    %r12, %r12              # i
    movq    %r8, %r13               # tmp row
.L2i:
    xorq    %rax, %rax
.L2bv:
    cmpq    %r14, %rax
    jg      .L2bs
    vmulpd  (%rbx,%rax,8), %ymm15, %ymm4
    vmovupd %ymm4, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .L2bv
.L2bs:
    cmpq    %rcx, %rax
    jge     .L2bend
    vmulsd  (%rbx,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rbx,%rax,8)
    incq    %rax
    jmp     .L2bs
.L2bend:
    xorq    %r15, %r15              # k
    movq    %r11, %rbp              # C row
.L2k:
    vbroadcastsd (%r13,%r15,8), %ymm2
    xorq    %rax, %rax
.L2v:
    cmpq    %r14, %rax
    jg      .L2s
    vmulpd  (%rbp,%rax,8), %ymm2, %ymm4
    vaddpd  (%rbx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rax,8)
    addq    $4, %rax
    jmp     .L2v
.L2s:
    cmpq    %rcx, %rax
    jge     .L2kend
    vmulsd  (%rbp,%rax,8), %xmm2, %xmm4
    vaddsd  (%rbx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rax,8)
    incq    %rax
    jmp     .L2s
.L2kend:
    leaq    (%rbp,%rcx,8), %rbp
    incq    %r15
    cmpq    %rsi, %r15
    jl      .L2k
    leaq    (%r13,%rsi,8), %r13
    leaq    (%rbx,%rcx,8), %rbx
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L2i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
