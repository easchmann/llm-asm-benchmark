    .text
    .globl atax
    .type atax, @function
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Lz_vec:
    leaq    4(%rax), %r10
    cmpq    %rsi, %r10
    jg      .Lz_tail
    vmovupd %ymm0, (%r8,%rax,8)
    movq    %r10, %rax
    jmp     .Lz_vec
.Lz_tail:
    cmpq    %rsi, %rax
    jge     .Lz_done
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lz_tail
.Lz_done:
    xorq    %r10, %r10          # i
    movq    %rdx, %r11          # row pointer
.Lrow:
    cmpq    %rdi, %r10
    jge     .Lend
    vxorpd  %xmm1, %xmm1, %xmm1
    xorq    %rax, %rax
.Ldot:
    cmpq    %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ldot
.Ldot_done:
    vmovsd  %xmm1, (%r9,%r10,8)
    vbroadcastsd %xmm1, %ymm3
    xorq    %rax, %rax
.Lupd_vec:
    leaq    4(%rax), %rdx
    cmpq    %rsi, %rdx
    jg      .Lupd_tail
    vmulpd  (%r11,%rax,8), %ymm3, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    movq    %rdx, %rax
    jmp     .Lupd_vec
.Lupd_tail:
    cmpq    %rsi, %rax
    jge     .Lupd_done
    vmovsd  (%r11,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    jmp     .Lupd_tail
.Lupd_done:
    leaq    (%r11,%rsi,8), %r11
    incq    %r10
    jmp     .Lrow
.Lend:
    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
