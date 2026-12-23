    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---------------- Part 1: tmp = alpha*A*B ----------------
    movq    56(%rsp), %r10          # B
    movq    %rsi, %r11
    andq    $-4, %r11               # vector bound for nj
    leaq    (,%rsi,8), %rbx         # nj*8
    movq    %r8, %r15               # tmp row ptr
    movq    %r9, %rbp               # A row ptr
    xorq    %r12, %r12              # i
.L1i:
    vxorpd  %ymm6, %ymm6, %ymm6
    xorq    %r14, %r14
.L1z:
    cmpq    %r11, %r14
    jge     .L1zs
    vmovupd %ymm6, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .L1z
.L1zs:
    cmpq    %rsi, %r14
    jge     .L1zd
    vmovsd  %xmm6, (%r15,%r14,8)
    incq    %r14
    jmp     .L1zs
.L1zd:
    xorq    %r13, %r13              # k
    movq    %r10, %rax              # B row ptr
.L1k:
    vmulsd  (%rbp,%r13,8), %xmm0, %xmm4     # alpha*A[i,k]
    vbroadcastsd %xmm4, %ymm5
    xorq    %r14, %r14
.L1j:
    cmpq    %r11, %r14
    jge     .L1js
    vmulpd  (%rax,%r14,8), %ymm5, %ymm7
    vaddpd  (%r15,%r14,8), %ymm7, %ymm7
    vmovupd %ymm7, (%r15,%r14,8)
    addq    $4, %r14
    jmp     .L1j
.L1js:
    cmpq    %rsi, %r14
    jge     .L1jd
    vmulsd  (%rax,%r14,8), %xmm4, %xmm7
    vaddsd  (%r15,%r14,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%r15,%r14,8)
    incq    %r14
    jmp     .L1js
.L1jd:
    addq    %rbx, %rax
    incq    %r13
    cmpq    %rdx, %r13
    jl      .L1k

    addq    %rbx, %r15
    leaq    (%rbp,%rdx,8), %rbp
    incq    %r12
    cmpq    %rdi, %r12
    jl      .L1i

    # ---------------- Part 2: D = beta*D + tmp*C ----------------
    movq    64(%rsp), %r10          # C
    movq    72(%rsp), %rbx          # D row ptr
    vbroadcastsd %xmm1, %ymm3
    movq    %rcx, %r11
    andq    $-4, %r11               # vector bound for nl
    leaq    (,%rcx,8), %rdx         # nl*8
    leaq    (,%rsi,8), %r9          # nj*8
    movq    %r8, %r15               # tmp row ptr
    xorq    %r12, %r12              # i
.L2i:
    xorq    %r14, %r14
.L2s:
    cmpq    %r11, %r14
    jge     .L2ss
    vmulpd  (%rbx,%r14,8), %ymm3, %ymm7
    vmovupd %ymm7, (%rbx,%r14,8)
    addq    $4, %r14
    jmp     .L2s
.L2ss:
    cmpq    %rcx, %r14
    jge     .L2sd
    vmulsd  (%rbx,%r14,8), %xmm1, %xmm7
    vmovsd  %xmm7, (%rbx,%r14,8)
    incq    %r14
    jmp     .L2ss
.L2sd:
    xorq    %r13, %r13              # k
    movq    %r10, %rax              # C row ptr
.L2k:
    vbroadcastsd (%r15,%r13,8), %ymm5
    xorq    %r14, %r14
.L2j:
    cmpq    %r11, %r14
    jge     .L2js
    vmulpd  (%rax,%r14,8), %ymm5, %ymm7
    vaddpd  (%rbx,%r14,8), %ymm7, %ymm7
    vmovupd %ymm7, (%rbx,%r14,8)
    addq    $4, %r14
    jmp     .L2j
.L2js:
    cmpq    %rcx, %r14
    jge     .L2jd
    vmulsd  (%rax,%r14,8), %xmm5, %xmm7
    vaddsd  (%rbx,%r14,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%rbx,%r14,8)
    incq    %r14
    jmp     .L2js
.L2jd:
    addq    %rdx, %rax
    incq    %r13
    cmpq    %rsi, %r13
    jl      .L2k

    addq    %r9, %r15
    addq    %rdx, %rbx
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
