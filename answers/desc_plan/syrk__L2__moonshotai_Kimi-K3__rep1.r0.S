    .text
    .globl  syrk
    .type   syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   n     = %rdi
#   m     = %rsi
#   alpha = %xmm0
#   beta  = %xmm1
#   C     = %rdx
#   A     = %rcx
syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12
    shlq    $3, %r12            # r12 = 8*m           (A row stride / row byte length)

    movq    %rdi, %r13
    shlq    $3, %r13            # r13 = 8*n           (C row stride)

    movq    %rsi, %r14
    andq    $-8, %r14
    shlq    $3, %r14            # r14 = 8*(m & ~7)    (bound for 8-wide pair loop)

    movq    %rsi, %r15
    andq    $-4, %r15
    shlq    $3, %r15            # r15 = 8*(m & ~3)    (bound incl. one 4-wide group)

    xorl    %r8d, %r8d          # r8  = i = 0
    movq    %rcx, %r10          # r10 = &A[i][0] = A
    movq    %rdx, %rbx          # rbx = &C[i][0] = C

.Louter:
    xorl    %r9d, %r9d          # r9  = j = 0
    movq    %rcx, %r11          # r11 = &A[j][0] = A

.Linner:
    # dot = A[i][0..m) . A[j][0..m)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm5, %ymm5, %ymm5
    xorl    %eax, %eax          # rax = kk = byte offset 0

.Lpairloop:                     # 8 doubles per iteration, two accumulators
    cmpq    %r14, %rax
    jge     .Lpairdone
    vmovupd (%r10,%rax), %ymm3
    vmovupd (%r11,%rax), %ymm6
    vmulpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd 32(%r10,%rax), %ymm4
    vmovupd 32(%r11,%rax), %ymm7
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    addq    $64, %rax
    jmp     .Lpairloop
.Lpairdone:

    cmpq    %r15, %rax          # one more 4-double group if (m>>2) is odd
    jge     .Lquaddone
    vmovupd (%r10,%rax), %ymm3
    vmovupd (%r11,%rax), %ymm6
    vmulpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rax
.Lquaddone:

    # horizontal sum of ymm2 + ymm5 into low double of xmm2
    vaddpd      %ymm5, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd      %xmm4, %xmm2, %xmm2
    vunpckhpd   %xmm2, %xmm2, %xmm4
    vaddsd      %xmm4, %xmm2, %xmm2

.Ltail:                         # scalar tail: exactly (m & 3) iterations
    cmpq    %r12, %rax
    jge     .Ltaildone
    vmovsd  (%r10,%rax), %xmm3
    vmulsd  (%r11,%rax), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rax
    jmp     .Ltail
.Ltaildone:

    # C[i][j] = alpha*dot + beta*C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rbx,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r9,8)

    addq    %r12, %r11          # &A[j+1][0]
    incq    %r9
    cmpq    %r8, %r9
    jle     .Linner             # while j <= i   (lower triangle incl. diagonal)

    addq    %r12, %r10          # &A[i+1][0]
    addq    %r13, %rbx          # &C[i+1][0]
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Louter             # while i < n

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
