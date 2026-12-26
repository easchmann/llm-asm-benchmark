    .text
    .globl fft
    .type fft, @function
fft:
    pushq   %rbx
    # logn = bsf(n)
    bsfq    %rdi, %r8
    xorq    %r9, %r9                # j
1:                                  # bit-reversal copy x -> y
    movq    %r9, %r10
    xorq    %r11, %r11
    movq    %r8, %rax
    testq   %rax, %rax
    jz      3f
2:
    shrq    $1, %r10
    adcq    %r11, %r11
    decq    %rax
    jnz     2b
3:
    movq    %r9, %rax
    shlq    $4, %rax
    vmovupd (%rdx,%rax), %xmm0
    movq    %r11, %rax
    shlq    $4, %rax
    vmovupd %xmm0, (%rcx,%rax)
    incq    %r9
    cmpq    %rdi, %r9
    jb      1b

    movq    $1, %r8                 # half
    movq    %rdi, %r9
    shlq    $3, %r9                 # twiddle stride in bytes = (n/2)*16
.Lstage:
    cmpq    %rdi, %r8
    jae     .Ldone
    movq    %r8, %rbx
    shlq    $4, %rbx                # half in bytes
    xorq    %r10, %r10              # k
.Lk:
    xorq    %r11, %r11              # m
    xorq    %rax, %rax              # twiddle byte offset
.Lm:
    movq    %r10, %rdx
    addq    %r11, %rdx
    shlq    $4, %rdx
    addq    %rcx, %rdx
    vmovupd (%rsi,%rax), %xmm1      # [c,d]
    vmovddup %xmm1, %xmm2           # [c,c]
    vpermilpd $3, %xmm1, %xmm3      # [d,d]
    vmovupd (%rdx,%rbx), %xmm4
    vmulpd  %xmm2, %xmm4, %xmm5
    vpermilpd $1, %xmm4, %xmm4
    vmulpd  %xmm3, %xmm4, %xmm4
    vaddsubpd %xmm4, %xmm5, %xmm5   # v = y[partner]*w
    vmovupd (%rdx), %xmm0
    vaddpd  %xmm5, %xmm0, %xmm6
    vsubpd  %xmm5, %xmm0, %xmm7
    vmovupd %xmm6, (%rdx)
    vmovupd %xmm7, (%rdx,%rbx)
    addq    %r9, %rax
    incq    %r11
    cmpq    %r8, %r11
    jb      .Lm
    leaq    (%r10,%r8,2), %r10
    cmpq    %rdi, %r10
    jb      .Lk
    shlq    $1, %r8
    shrq    $1, %r9
    jmp     .Lstage
.Ldone:
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
