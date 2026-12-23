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
    andq    $-4, %r11            # n rounded down to a multiple of 4
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Ldot4:
    cmpq    %r11, %rax
    jge     .Ldot4_done
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot4
.Ldot4_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot1:
    cmpq    %rsi, %rax
    jge     .Ldot1_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot1
.Ldot1_done:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    vbroadcastsd %xmm0, %ymm0
    xorl    %eax, %eax
.Lupd4:
    cmpq    %r11, %rax
    jge     .Lupd4_done
    vmulpd  (%rdx,%rax,8), %ymm0, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lupd4
.Lupd4_done:
.Lupd1:
    cmpq    %rsi, %rax
    jge     .Lupd1_done
    vmulsd  (%rdx,%rax,8), %xmm0, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupd1
.Lupd1_done:
    leaq    (%rdx,%rsi,8), %rdx
    decq    %rdi
    jnz     .Lrow
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
