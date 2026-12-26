    .text
    .globl syrk
    .type syrk, @function
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r11              # Ai pointer
    shlq    $3, %rsi                # m in bytes
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %rcx, %rax              # Aj pointer = A
    xorq    %r9, %r9                # j = 0
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %r10, %r10
.Lk4:
    addq    $32, %r10
    cmpq    %rsi, %r10
    jg      .Lk4done
    vmovupd -32(%r11,%r10), %ymm4
    vmulpd  -32(%rax,%r10), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    jmp     .Lk4
.Lk4done:
    subq    $32, %r10
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Lk1:
    cmpq    %rsi, %r10
    jge     .Lk1done
    vmovsd  (%r11,%r10), %xmm4
    vmulsd  (%rax,%r10), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    addq    $8, %r10
    jmp     .Lk1
.Lk1done:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%r9,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r9,8)
    addq    %rsi, %rax
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj
    incq    %r8
    addq    %rsi, %r11
    movq    %rdi, %r10
    shlq    $3, %r10
    addq    %r10, %rdx
    jmp     .Li
.Ldone:
    vzeroupper
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
