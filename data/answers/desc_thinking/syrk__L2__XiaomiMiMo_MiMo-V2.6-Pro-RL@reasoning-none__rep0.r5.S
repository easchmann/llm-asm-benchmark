    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C
    movq    %rcx, %r15          # A

    subq    $32, %rsp
    vmovsd  %xmm0, (%rsp)
    vmovsd  %xmm1, 8(%rsp)
    vbroadcastsd (%rsp), %ymm14   # alpha in all 4 lanes
    vbroadcastsd 8(%rsp), %ymm13  # beta  in all 4 lanes

    xorq    %r9, %r9              # i = 0

.Li:
    cmpq    %r12, %r9
    jge     .Ldone

    # row = &C[i][0]
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8    # C row i

    # Ai = &A[i][0]
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rbx   # A row i

    xorq    %r10, %r10              # j = 0

.Lj:
    cmpq    %r9, %r10
    jg      .Lnext_i

    # Aj = &A[j][0]
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r11   # A row j

    # ---- compute dot(Ai, Aj, m) ----
    vpxord  %ymm8, %ymm8, %ymm8     # acc_lo = 0
    vpxord  %ymm9, %ymm9, %ymm9     # acc_hi = 0

    movq    %rbx, %rdx              # p = Ai
    movq    %r11, %rcx              # q = Aj

    movq    %r13, %rax
    andq    $-8, %rax               # k8 = m & ~7
    testq   %rax, %rax
    jz      .Ltail

.Lvec8:
    vmovupd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm8, %ymm8
    vmovupd 32(%rdx), %ymm3
    vmovupd 32(%rcx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm9, %ymm9
    addq    $64, %rdx
    addq    $64, %rcx
    subq    $8, %rax
    jnz     .Lvec8

.Ltail:
    movq    %r13, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .Lred

.Ltv:
    vmovupd (%rdx), %xmm1
    vmovupd (%rcx), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm8, %xmm8
    addq    $16, %rdx
    addq    $16, %rcx
    subq    $2, %rax
    jg      .Ltv
    # if odd number remain: handle last element scalar
    testq   %rax, %rax
    jns     .Lred
    addq    $16, %rdx               # roll back the over-shot
    addq    $16, %rcx
    vmovsd  -16(%rdx), %xmm1
    vmovsd  -16(%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm8, %xmm8

.Lred:
    vextractf128 $1, %ymm8, %xmm1
    vextractf128 $1, %ymm9, %xmm2
    vaddpd  %xmm8, %xmm1, %xmm8
    vaddpd  %xmm9, %xmm2, %xmm9
    vaddpd  %xmm8, %xmm9, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8   # xmm8 = dot

    vmulsd  %xmm14, %xmm8, %xmm8   # alpha * dot
    vmovsd  (%r8, %r10, 8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1   # beta * C[i][j]
    vaddsd  %xmm1, %xmm8, %xmm8
    vmovsd  %xmm8, (%r8, %r10, 8)

    incq    %r10
    jmp     .Lj

.Lnext_i:
    incq    %r9
    jmp     .Li

.Ldone:
    addq    $32, %rsp
    vzeroupper
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
