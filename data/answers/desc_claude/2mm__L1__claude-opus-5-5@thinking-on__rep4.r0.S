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
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %rbp          # D
    vbroadcastsd %xmm0, %ymm5       # alpha
    vbroadcastsd %xmm1, %ymm6       # beta
    vxorpd  %ymm7, %ymm7, %ymm7     # zero

    movq    %r9, %r14               # A row ptr
    movq    %rdi, %r9               # save ni
    movq    %r8, %r13               # tmp row ptr
    movq    %r9, %r12               # i counter
    movq    %rsi, %rdi
    andq    $-4, %rdi               # nj4

# ---------------- Phase 1: tmp = alpha * A * B ----------------
.L1i:
    xorl    %eax, %eax
.Lz4:
    cmpq    %rdi, %rax
    jae     .Lz1
    vmovupd %ymm7, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lz1:
    cmpq    %rsi, %rax
    jae     .Lzd
    vmovsd  %xmm7, (%r13,%rax,8)
    incq    %rax
    jmp     .Lz1
.Lzd:
    xorl    %r15d, %r15d
    movq    %r10, %rbx              # B row ptr
.L1k:
    vbroadcastsd (%r14,%r15,8), %ymm2
    xorl    %eax, %eax
.La4:
    cmpq    %rdi, %rax
    jae     .La1
    vmulpd  (%rbx,%rax,8), %ymm2, %ymm3
    vaddpd  (%r13,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .La4
.La1:
    cmpq    %rsi, %rax
    jae     .Lad
    vmulsd  (%rbx,%rax,8), %xmm2, %xmm3
    vaddsd  (%r13,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .La1
.Lad:
    leaq    (%rbx,%rsi,8), %rbx
    incq    %r15
    cmpq    %rdx, %r15
    jb      .L1k

    xorl    %eax, %eax
.Ls4:
    cmpq    %rdi, %rax
    jae     .Ls1
    vmulpd  (%r13,%rax,8), %ymm5, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Ls1:
    cmpq    %rsi, %rax
    jae     .Lsd
    vmulsd  (%r13,%rax,8), %xmm5, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .Ls1
.Lsd:
    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rdx,8), %r14
    decq    %r12
    jnz     .L1i

# ---------------- Phase 2: D = beta*D + tmp * C ----------------
    movq    %r8, %r13               # tmp row ptr
    movq    %rbp, %r14              # D row ptr
    movq    %r9, %r12               # i counter
    movq    %rcx, %rdi
    andq    $-4, %rdi               # nl4
.L2i:
    xorl    %eax, %eax
.Lb4:
    cmpq    %rdi, %rax
    jae     .Lb1
    vmulpd  (%r14,%rax,8), %ymm6, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lb4
.Lb1:
    cmpq    %rcx, %rax
    jae     .Lbd
    vmulsd  (%r14,%rax,8), %xmm6, %xmm3
    vmovsd  %xmm3, (%r14,%rax,8)
    incq    %rax
    jmp     .Lb1
.Lbd:
    xorl    %r15d, %r15d
    movq    %r11, %rbx              # C row ptr
.L2k:
    vbroadcastsd (%r13,%r15,8), %ymm2
    xorl    %eax, %eax
.Lc4:
    cmpq    %rdi, %rax
    jae     .Lc1
    vmulpd  (%rbx,%rax,8), %ymm2, %ymm3
    vaddpd  (%r14,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lc4
.Lc1:
    cmpq    %rcx, %rax
    jae     .Lcd
    vmulsd  (%rbx,%rax,8), %xmm2, %xmm3
    vaddsd  (%r14,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rax,8)
    incq    %rax
    jmp     .Lc1
.Lcd:
    leaq    (%rbx,%rcx,8), %rbx
    incq    %r15
    cmpq    %rsi, %r15
    jb      .L2k

    leaq    (%r13,%rsi,8), %r13
    leaq    (%r14,%rcx,8), %r14
    decq    %r12
    jnz     .L2i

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
