    .text
    .globl atax
    .type atax, @function
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # zero y
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero:
    cmpq    %rsi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero
.Lzero_done:
    xorl    %r10d, %r10d            # i = 0
    leaq    -3(%rsi), %r11          # vector loop limit
.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone

    # phase 1: dot = row . x
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Ldot4:
    cmpq    %r11, %rax
    jge     .Ldot4_end
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot4
.Ldot4_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot1:
    cmpq    %rsi, %rax
    jge     .Ldot1_end
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot1
.Ldot1_end:
    vmovsd  %xmm0, (%r9,%r10,8)

    # phase 2: y += row * tmp[i]
    vbroadcastsd (%r9,%r10,8), %ymm2
    xorl    %eax, %eax
.Lax4:
    cmpq    %r11, %rax
    jge     .Lax4_end
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lax4
.Lax4_end:
.Lax1:
    cmpq    %rsi, %rax
    jge     .Lax1_end
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lax1
.Lax1_end:
    leaq    (%rdx,%rsi,8), %rdx
    incq    %r10
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
