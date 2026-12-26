# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    leaq    0(,%rdi,8), %rbx        # rbx = m*8 (row stride of A)
    leaq    0(,%rsi,8), %r12        # r12 = n*8 (row stride of B)
    movq    %rsi, %r14
    andq    $-4, %r14               # r14 = n rounded down to multiple of 4
    vbroadcastsd %xmm0, %ymm2       # ymm2 = alpha x4

    xorq    %r8, %r8                # i = 0
    movq    %rcx, %r9               # r9 = &B[i][0]

.Li_loop:
    leaq    1(%r8), %r10            # k = i+1
    leaq    (%r9,%r12), %r11        # r11 = &B[k][0]
    movq    %r10, %r13
    imulq   %rdi, %r13
    addq    %r8, %r13
    leaq    (%rdx,%r13,8), %r13     # r13 = &A[k][i]

.Lk_loop:
    cmpq    %rdi, %r10
    jge     .Lscale

    vbroadcastsd (%r13), %ymm1      # a = A[k][i]
    xorl    %eax, %eax              # j = 0
.Lj4:
    cmpq    %r14, %rax
    jge     .Ljt
    vmulpd  (%r11,%rax,8), %ymm1, %ymm3
    vaddpd  (%r9,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %rax
    jge     .Lk_next
    vmulsd  (%r11,%rax,8), %xmm1, %xmm3
    vaddsd  (%r9,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%rax,8)
    incq    %rax
    jmp     .Ljt

.Lk_next:
    incq    %r10
    addq    %r12, %r11
    addq    %rbx, %r13
    jmp     .Lk_loop

.Lscale:
    xorl    %eax, %eax
.Ls4:
    cmpq    %r14, %rax
    jge     .Lst
    vmulpd  (%r9,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Lst:
    cmpq    %rsi, %rax
    jge     .Li_next
    vmulsd  (%r9,%rax,8), %xmm2, %xmm3
    vmovsd  %xmm3, (%r9,%rax,8)
    incq    %rax
    jmp     .Lst

.Li_next:
    incq    %r8
    addq    %r12, %r9
    cmpq    %rdi, %r8
    jl      .Li_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
