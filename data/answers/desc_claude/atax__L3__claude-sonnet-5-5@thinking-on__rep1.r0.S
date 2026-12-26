    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %r10d, %r10d
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero:
    cmpq    %rsi, %r10
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lzero
.Lzero_done:
    leaq    (,%rsi,8), %rax        # row stride in bytes
    movq    %rsi, %r11
    andq    $-4, %r11              # vector limit

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Ldot_v:
    cmpq    %r11, %r10
    jge     .Ldot_v_done
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_v
.Ldot_v_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot_s:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_s
.Ldot_done:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    vbroadcastsd %xmm0, %ymm2

    xorl    %r10d, %r10d
.Lupd_v:
    cmpq    %r11, %r10
    jge     .Lupd_v_done
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd_v
.Lupd_v_done:
.Lupd_s:
    cmpq    %rsi, %r10
    jge     .Lupd_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupd_s
.Lupd_done:
    addq    %rax, %rdx
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
