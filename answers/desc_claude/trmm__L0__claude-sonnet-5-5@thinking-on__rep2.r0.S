    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbx
    vbroadcastsd %xmm0, %ymm1
    xorq    %r8, %r8            # i
    movq    %rcx, %r9           # pointer to row i of B
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    1(%r8), %r10        # k = i+1
    leaq    (%r9,%rsi,8), %r11  # row k pointer
    movq    %r10, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %rax # &A[k*m+i]
.Lk:
    cmpq    %rdi, %r10
    jge     .Lscale
    vbroadcastsd (%rax), %ymm2
    xorq    %rbx, %rbx
.Lv:
    addq    $4, %rbx
    cmpq    %rsi, %rbx
    jg      .Lvt
    vmulpd  -32(%r11,%rbx,8), %ymm2, %ymm3
    vaddpd  -32(%r9,%rbx,8), %ymm3, %ymm3
    vmovupd %ymm3, -32(%r9,%rbx,8)
    jmp     .Lv
.Lvt:
    subq    $4, %rbx
.Ls:
    cmpq    %rsi, %rbx
    jge     .Lkn
    vmovsd  (%r11,%rbx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r9,%rbx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Ls
.Lkn:
    incq    %r10
    leaq    (%r11,%rsi,8), %r11
    leaq    (%rax,%rdi,8), %rax
    jmp     .Lk
.Lscale:
    xorq    %rbx, %rbx
.Lv2:
    addq    $4, %rbx
    cmpq    %rsi, %rbx
    jg      .Lvt2
    vmulpd  -32(%r9,%rbx,8), %ymm1, %ymm3
    vmovupd %ymm3, -32(%r9,%rbx,8)
    jmp     .Lv2
.Lvt2:
    subq    $4, %rbx
.Ls2:
    cmpq    %rsi, %rbx
    jge     .Lnexti
    vmovsd  (%r9,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%rbx,8)
    incq    %rbx
    jmp     .Ls2
.Lnexti:
    leaq    (%r9,%rsi,8), %r9
    incq    %r8
    jmp     .Li
.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
