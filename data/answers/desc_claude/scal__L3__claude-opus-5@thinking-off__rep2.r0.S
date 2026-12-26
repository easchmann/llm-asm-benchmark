    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1       # ymm1 = a a a a

    movq    %rdi, %rcx
    shrq    $4, %rcx                # number of 16-element blocks
    jz      .Ltail8
    xorq    %rax, %rax              # index in elements

.Lloop16:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    decq    %rcx
    jnz     .Lloop16

    leaq    (%rsi,%rax,8), %rsi
    subq    %rax, %rdi
    jmp     .Ltail8

.Ltail8:
    cmpq    $8, %rdi
    jb      .Ltail4
    vmulpd  (%rsi), %ymm1, %ymm2
    vmulpd  32(%rsi), %ymm1, %ymm3
    vmovupd %ymm2, (%rsi)
    vmovupd %ymm3, 32(%rsi)
    addq    $64, %rsi
    subq    $8, %rdi

.Ltail4:
    cmpq    $4, %rdi
    jb      .Ltail2
    vmulpd  (%rsi), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi

.Ltail2:
    cmpq    $2, %rdi
    jb      .Ltail1
    vmulpd  (%rsi), %xmm1, %xmm2
    vmovupd %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $2, %rdi

.Ltail1:
    testq   %rdi, %rdi
    jz      .Lend
    vmulsd  (%rsi), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi)

.Lend:
    vzeroupper
.Ldone:
    ret
    .size scal, .-scal
