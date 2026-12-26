    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq    %r8, %r8                # i = 0
    movq    %rsi, %r9               # row pointer
    leaq    (,%rdi,8), %r11         # row stride in bytes
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %r10, %r10              # j = 0
    leaq    1(%r8), %rax            # len = i+1
    leaq    -7(%rax), %rsi          # rsi = len-7 (limit for 8-wide loop); rsi no longer needed as L
.Lvec8:
    cmpq    %rsi, %r10
    jge     .Lvec4chk
    vmovupd (%r9,%r10,8), %ymm2
    vmovupd 32(%r9,%r10,8), %ymm3
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r10,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r10
    jmp     .Lvec8
.Lvec4chk:
    vaddpd  %ymm1, %ymm0, %ymm0
    leaq    -3(%rax), %rsi
    cmpq    %rsi, %r10
    jge     .Lhsum
    vmovupd (%r9,%r10,8), %ymm2
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq    %rax, %r10
    jge     .Lstore
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r11, %r9
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
