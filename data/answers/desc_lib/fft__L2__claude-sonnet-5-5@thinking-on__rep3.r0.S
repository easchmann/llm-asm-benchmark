    .text
    .globl fft
    .type fft, @function
fft:
    # rdi=n, rsi=tw, rdx=x, rcx=y
    bsfq    %rdi, %r8              # r8 = log2(n)
    xorl    %r9d, %r9d             # i = 0
1:  cmpq    %rdi, %r9
    jge     4f
    movq    %r9, %r10
    xorl    %r11d, %r11d
    movq    %r8, %rax
2:  testq   %rax, %rax
    jz      3f
    addq    %r11, %r11
    shrq    $1, %r10
    adcq    $0, %r11
    decq    %rax
    jmp     2b
3:  shlq    $4, %r11
    movq    %r9, %r10
    shlq    $4, %r10
    movups  (%rdx,%r10), %xmm0
    movups  %xmm0, (%rcx,%r11)
    incq    %r9
    jmp     1b
4:
    movq    %rdi, %rax
    shlq    $4, %rax
    movq    %rax, -8(%rsp)         # n*16 bytes
    movq    %rax, %r10
    shrq    $1, %r10               # step bytes = n*8
    movl    $32, %r9d              # len in bytes
.Lstage:
    cmpq    -8(%rsp), %r9
    jg      .Ldone
    movq    %r9, %r8
    shrq    $1, %r8                # half in bytes
    movq    %rcx, %r11
.Lk:
    movq    %r11, %rax
    subq    %rcx, %rax
    cmpq    -8(%rsp), %rax
    jge     .Lnext
    leaq    (%r11,%r8), %rdi
    movq    %rsi, %rdx
    xorl    %eax, %eax
.Lj:
    vmovddup (%rdx), %xmm3
    vmovddup 8(%rdx), %xmm0
    vmovupd (%rdi,%rax), %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vmulpd  %xmm3, %xmm1, %xmm1
    vmulpd  %xmm0, %xmm2, %xmm2
    vaddsubpd %xmm2, %xmm1, %xmm1
    vmovupd (%r11,%rax), %xmm4
    vaddpd  %xmm1, %xmm4, %xmm5
    vsubpd  %xmm1, %xmm4, %xmm6
    vmovupd %xmm5, (%r11,%rax)
    vmovupd %xmm6, (%rdi,%rax)
    addq    %r10, %rdx
    addq    $16, %rax
    cmpq    %r8, %rax
    jl      .Lj
    addq    %r9, %r11
    jmp     .Lk
.Lnext:
    shlq    $1, %r9
    shrq    $1, %r10
    jmp     .Lstage
.Ldone:
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
