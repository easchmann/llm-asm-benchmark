    .text
    .globl trmm
    .type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm1          # alpha in all lanes

    leaq    0(,%rsi,8), %r12           # r12 = row bytes of B (n*8)
    leaq    0(,%rdi,8), %r13           # r13 = row bytes of A (m*8)
    movq    %rdi, %rax
    imulq   %r12, %rax                 # m*n*8
    leaq    (%rcx,%rax), %r14          # r14 = end of B
    leaq    (%rdx,%r13), %r15          # r15 = &A[1][0] (A[i+1][i] for i=0)
    movq    %rsi, %rbx
    andq    $-4, %rbx                  # rbx = n rounded down to multiple of 4
    movq    %rcx, %r9                  # r9 = Bi pointer

.Louter:
    leaq    (%r9,%r12), %r11           # r11 = Bk pointer (k = i+1)
    movq    %r15, %r10                 # r10 = &A[k][i]
.Lkloop:
    cmpq    %r14, %r11
    jae     .Lscale
    vbroadcastsd (%r10), %ymm2
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jae     .Lktail
.Lkvec:
    vmulpd  (%r11,%rax,8), %ymm2, %ymm3
    vaddpd  (%r9,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lkvec
.Lktail:
    cmpq    %rsi, %rax
    jae     .Lknext
.Lktail_loop:
    vmulsd  (%r11,%rax,8), %xmm2, %xmm3
    vaddsd  (%r9,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lktail_loop
.Lknext:
    addq    %r12, %r11
    addq    %r13, %r10
    jmp     .Lkloop

.Lscale:
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jae     .Lstail
.Lsvec:
    vmulpd  (%r9,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lsvec
.Lstail:
    cmpq    %rsi, %rax
    jae     .Lnexti
.Lstail_loop:
    vmulsd  (%r9,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%r9,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lstail_loop
.Lnexti:
    addq    %r12, %r9
    leaq    8(%r15,%r13), %r15         # next A[i+1][i]
    cmpq    %r14, %r9
    jb      .Louter

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
