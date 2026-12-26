    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %eax, %eax
.Lzero:
    cmpq    %rsi, %rax
    jge     .Lzero_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero
.Lzero_done:
    movq    %rsi, %r11
    andq    $-4, %r11            # n rounded down to multiple of 4
    xorl    %r10d, %r10d         # i = 0
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Ldot:
    cmpq    %r11, %rax
    jge     .Ldot_end
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot
.Ldot_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot_tail:
    cmpq    %rsi, %rax
    jge     .Ldot_store
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_tail
.Ldot_store:
    vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd %xmm0, %ymm2
    xorl    %eax, %eax
.Lupd:
    cmpq    %r11, %rax
    jge     .Lupd_tail
    vmulpd  (%rdx,%rax,8), %ymm2, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lupd
.Lupd_tail:
    cmpq    %rsi, %rax
    jge     .Lrow_end
    vmulsd  (%rdx,%rax,8), %xmm0, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupd_tail
.Lrow_end:
    leaq    (%rdx,%rsi,8), %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
