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

    vbroadcastsd %xmm0, %ymm15          # alpha broadcast
    leaq    0(,%rsi,8), %r8             # row stride of B in bytes
    leaq    0(,%rdi,8), %r9             # row stride of A in bytes
    movq    %rsi, %rbx
    andq    $-4, %rbx                   # n rounded down to multiple of 4
    xorq    %r10, %r10                  # i = 0
    movq    %rcx, %r11                  # r11 = &B[i][0]

.Li:
    cmpq    %rdi, %r10
    jge     .Ldone
    leaq    1(%r10), %r12               # k = i+1
    leaq    (%r11,%r8), %r13            # r13 = &B[k][0]
    movq    %r12, %r14
    imulq   %r9, %r14                   # (i+1)*m*8
    leaq    (%r14,%r10,8), %r14         # + i*8
    addq    %rdx, %r14                  # r14 = &A[i+1][i]

.Lk:
    cmpq    %rdi, %r12
    jge     .Lscale
    vbroadcastsd (%r14), %ymm1          # a = A[k][i]
    xorl    %eax, %eax                  # j = 0
.Lj4:
    cmpq    %rbx, %rax
    jge     .Lj1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r11,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %rax
    jge     .Lknext
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r11,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lj1
.Lknext:
    addq    %r8, %r13
    addq    %r9, %r14
    incq    %r12
    jmp     .Lk

.Lscale:
    xorl    %eax, %eax
.Ls4:
    cmpq    %rbx, %rax
    jge     .Ls1
    vmulpd  (%r11,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Ls4
.Ls1:
    cmpq    %rsi, %rax
    jge     .Linext
    vmulsd  (%r11,%rax,8), %xmm15, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Ls1

.Linext:
    addq    %r8, %r11
    incq    %r10
    jmp     .Li

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
