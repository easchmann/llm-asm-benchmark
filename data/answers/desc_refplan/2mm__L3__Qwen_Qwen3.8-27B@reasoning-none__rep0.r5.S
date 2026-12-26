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

    movq    48(%rsp), %r10    # B
    movq    56(%rsp), %r11    # C
    movq    64(%rsp), %r12    # D

    # Phase 1
    testq   %rdi, %rdi
    jle     .Lp1e

    movq    $0, %rbx
.Lp1i:
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r13

    movq    %rsi, %rax
    leaq    (%r13,%rax,8), %rcx
.Lp1z:
    cmpq    %r13, %rcx
    jge     .Lp1zd
    xorpd   %xmm6, %xmm6
    movsd   %xmm6, (%rcx)
    addq    $8, %rcx
    jmp     .Lp1z
.Lp1zd:

    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r14

    movq    $0, %rbp
.Lp1k:
    cmpq    %rdx, %rbp
    jge     .Lp1ke

    movsd   (%r14,%rbp,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4

    movq    %rbp, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r15

    movq    $0, %rax
.Lp1j:
    cmpq    %rsi, %rax
    jge     .Lp1je

    movsd   (%r15,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    movsd   (%r13,%rax,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r13,%rax,8)

    addq    $1, %rax
    jmp     .Lp1j
.Lp1je:

    addq    $1, %rbp
    jmp     .Lp1k
.Lp1ke:

    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lp1i
.Lp1e:

    # Phase 2
    testq   %rdi, %rdi
    jle     .Lp2e

    movq    $0, %rbx
.Lp2i:
    movq    %rbx, %rax
    imulq   %rcx, %rax
    leaq    (%r12,%rax,8), %r13   # r13 = &D[i][0]
    leaq    (%r12,%rax,8), %r15   # save D[i] base in r15

    movq    %rcx, %rax
    leaq    (%r13,%rax,8), %rcx
.Lp2s:
    cmpq    %r13, %rcx
    jge     .Lp2sd
    vmulsd  %xmm1, (%r13), %xmm6
    movsd   %xmm6, (%r13)
    addq    $8, %r13
    jmp     .Lp2s
.Lp2sd:

    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r14

    movq    $0, %rbp
.Lp2j:
    cmpq    %rsi, %rbp
    jge     .Lp2je

    movsd   (%r14,%rbp,8), %xmm2

    movq    %rbp, %rax
    imulq   %rcx, %rax
    leaq    (%r11,%rax,8), %r15   # r15 = &C[j][0] (overwrites D[i] base, that's ok)

    movq    $0, %rax
.Lp2l:
    cmpq    %rcx, %rax
    jge     .Lp2le

    movsd   (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    # D[i][l] is at r12 + i*nl + l
    # We have r15 = &C[j][0], but we need &D[i][l]
    # D[i][l] = D + i*nl + l
    # Let me recompute: i is in rbx, nl in rcx
    movq    %rbx, %r13
    imulq   %rcx, %r13
    leaq    (%r12,%r13,8,%rax,8), %r14   # r14 = &D[i][l]

    movsd   (%r14), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r14)

    addq    $1, %rax
    jmp     .Lp2l
.Lp2le:

    addq    $1, %rbp
    jmp     .Lp2j
.Lp2je:

    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lp2i
.Lp2e:

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
