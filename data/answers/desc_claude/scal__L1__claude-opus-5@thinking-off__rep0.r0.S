    .text
    .globl  scal
    .type   scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1          # ymm1 = [a,a,a,a]

    movq    %rdi, %rcx
    shrq    $4, %rcx                   # number of 16-element blocks
    jz      .Ltail8
    xorq    %rax, %rax                 # index in elements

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
    jmp     .Lafter16

.Ltail8:
    xorq    %rax, %rax

.Lafter16:
    movq    %rdi, %rcx
    subq    %rax, %rcx                 # remaining elements
    cmpq    $8, %rcx
    jb      .Ltail4

    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmovupd %ymm2, (%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    addq    $8, %rax
    subq    $8, %rcx

.Ltail4:
    cmpq    $4, %rcx
    jb      .Ltail1

    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx

.Ltail1:
    testq   %rcx, %rcx
    jz      .Lend

.Lloop1:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jnz     .Lloop1

.Lend:
    vzeroupper
.Ldone:
    ret
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
