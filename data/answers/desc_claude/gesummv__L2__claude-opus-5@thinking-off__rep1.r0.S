    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm14      # not strictly needed, keep scalars
    vmovapd %xmm0, %xmm12           # alpha scalar
    vmovapd %xmm1, %xmm13           # beta scalar

    movq    %rdi, %r10              # n
    movq    %rdi, %r11
    shlq    $3, %r11                # n*8 = row stride in bytes

    xorq    %rbx, %rbx              # i = 0
    movq    %rsi, %r12              # A row ptr
    movq    %rdx, %r13              # B row ptr

.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # accA
    vxorpd  %ymm1, %ymm1, %ymm1     # accB
    vxorpd  %ymm2, %ymm2, %ymm2     # accA2
    vxorpd  %ymm3, %ymm3, %ymm3     # accB2

    xorq    %rax, %rax              # j = 0
    movq    %r10, %rbp
    andq    $-8, %rbp               # n8 = n & ~7
    jz      .Ltail4_setup

.Lloop8:
    vmovupd (%r12,%rax,8), %ymm4
    vmovupd 32(%r12,%rax,8), %ymm5
    vmovupd (%r13,%rax,8), %ymm6
    vmovupd 32(%r13,%rax,8), %ymm7
    vmovupd (%r8,%rax,8), %ymm8
    vmovupd 32(%r8,%rax,8), %ymm9
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm8, %ymm6, %ymm6
    vmulpd  %ymm9, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $8, %rax
    cmpq    %rbp, %rax
    jb      .Lloop8

.Ltail4_setup:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1

    # remaining count
    movq    %r10, %rbp
    subq    %rax, %rbp              # rem
    cmpq    $4, %rbp
    jb      .Lhoriz

    vmovupd (%r12,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm6
    vmovupd (%r8,%rax,8), %ymm8
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm8, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    addq    $4, %rax

.Lhoriz:
    # horizontal sum of ymm0 -> xmm10 (scalar), ymm1 -> xmm11
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm10

    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm11

    cmpq    %r10, %rax
    jae     .Lstore

.Lscalar:
    vmovsd  (%r8,%rax,8), %xmm8
    vmovsd  (%r12,%rax,8), %xmm4
    vmovsd  (%r13,%rax,8), %xmm6
    vmulsd  %xmm8, %xmm4, %xmm4
    vmulsd  %xmm8, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm10, %xmm10
    vaddsd  %xmm6, %xmm11, %xmm11
    incq    %rax
    cmpq    %r10, %rax
    jb      .Lscalar

.Lstore:
    vmovsd  %xmm10, (%rcx,%rbx,8)       # tmp[i] = A row dot x
    vmulsd  %xmm12, %xmm10, %xmm10      # alpha * sa
    vmulsd  %xmm13, %xmm11, %xmm11      # beta  * sb
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r9,%rbx,8)

    addq    %r11, %r12
    addq    %r11, %r13
    incq    %rbx
    cmpq    %r10, %rbx
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
