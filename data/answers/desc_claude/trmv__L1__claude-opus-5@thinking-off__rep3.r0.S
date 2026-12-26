    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx

    xorq    %r8, %r8            # i = 0
    movq    %rsi, %r9           # row ptr = L + i*n

.Lrow:
    leaq    1(%r8), %r10        # m = i+1 elements in this row
    xorq    %r11, %r11          # j = 0

    vxorpd  %xmm0, %xmm0, %xmm0 # scalar acc
    vxorpd  %xmm1, %xmm1, %xmm1 # vector acc 0
    vxorpd  %xmm2, %xmm2, %xmm2 # vector acc 1

    movq    %r10, %rbx
    andq    $-8, %rbx
    testq   %rbx, %rbx
    je      .Lblk4

.Lloop8:
    vmovupd (%r9,%r11,8), %ymm3
    vmovupd 32(%r9,%r11,8), %ymm4
    vmovupd (%rdx,%r11,8), %ymm5
    vmovupd 32(%rdx,%r11,8), %ymm6
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %r11
    cmpq    %rbx, %r11
    jb      .Lloop8

.Lblk4:
    vaddpd  %ymm2, %ymm1, %ymm1
    movq    %r10, %rbx
    subq    %r11, %rbx
    cmpq    $4, %rbx
    jb      .Lhorz

    vmovupd (%r9,%r11,8), %ymm3
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %r11

.Lhorz:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail:
    cmpq    %r10, %r11
    jae     .Lstore
    vmovsd  (%r9,%r11,8), %xmm3
    vmovsd  (%rdx,%r11,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %r11
    jmp     .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    incq    %r8
    leaq    (%r9,%rdi,8), %r9
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
    popq    %rbx
.Ldone:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
