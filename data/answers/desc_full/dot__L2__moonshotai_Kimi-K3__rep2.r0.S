    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns x . y in xmm0
dot:
    xorl    %eax, %eax              # i = 0
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator 1
    vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator / result

    movq    %rdi, %rcx
    shrq    $3, %rcx                # number of 8-element blocks
    je      .Lcheck4

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm3
    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    decq    %rcx
    jne     .Lloop8

.Lcheck4:
    movq    %rdi, %rcx
    subq    %rax, %rcx              # remaining elements
    cmpq    $4, %rcx
    jl      .Lreduce
    vmovupd (%rsi,%rax,8), %ymm3
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax

.Lreduce:                           # horizontal sum of ymm1 + ymm2 -> xmm0
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0

.Ltail:                             # remaining 0-3 elements, scalar
    cmpq    %rax, %rdi
    jle     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
