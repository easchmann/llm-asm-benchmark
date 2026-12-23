    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    vbroadcastsd %xmm0, %ymm15
    movq    %rdi, %rbx
    shlq    $3, %rbx            # A row stride in bytes
    movq    %rsi, %r12
    shlq    $3, %r12            # B row stride in bytes
    movq    %rcx, %r13          # pointer to B row i
    xorq    %r8, %r8            # i
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorq    %r9, %r9            # j
.Lvec:
    leaq    4(%r9), %rax
    cmpq    %rsi, %rax
    jg      .Ltail
    vmovupd (%r13,%r9,8), %ymm0
    movq    %rdi, %r10
    subq    %r8, %r10
    decq    %r10                # k count
    leaq    1(%r8), %r11
    imulq   %rdi, %r11
    addq    %r8, %r11
    leaq    (%rdx,%r11,8), %r11 # &A[(i+1)*m+i]
    leaq    (%r13,%r12), %rax
    leaq    (%rax,%r9,8), %rax  # &B[(i+1)*n+j]
.Lkv:
    testq   %r10, %r10
    jz      .Lkvend
    vbroadcastsd (%r11), %ymm1
    vmulpd  (%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %rbx, %r11
    addq    %r12, %rax
    decq    %r10
    jmp     .Lkv
.Lkvend:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r9,8)
    addq    $4, %r9
    jmp     .Lvec
.Ltail:
    cmpq    %rsi, %r9
    jge     .Lnext
    vmovsd  (%r13,%r9,8), %xmm0
    movq    %rdi, %r10
    subq    %r8, %r10
    decq    %r10
    leaq    1(%r8), %r11
    imulq   %rdi, %r11
    addq    %r8, %r11
    leaq    (%rdx,%r11,8), %r11
    leaq    (%r13,%r12), %rax
    leaq    (%rax,%r9,8), %rax
.Lks:
    testq   %r10, %r10
    jz      .Lksend
    vmovsd  (%r11), %xmm1
    vmulsd  (%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %rbx, %r11
    addq    %r12, %rax
    decq    %r10
    jmp     .Lks
.Lksend:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r9,8)
    incq    %r9
    jmp     .Ltail
.Lnext:
    addq    %r12, %r13
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
