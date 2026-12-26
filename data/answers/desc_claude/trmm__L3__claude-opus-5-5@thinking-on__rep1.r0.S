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

    vmovsd      %xmm0, %xmm0, %xmm14        # scalar alpha
    vbroadcastsd %xmm0, %ymm15              # vector alpha

    leaq    (,%rsi,8), %r10                 # row bytes of B = n*8
    leaq    (,%rdi,8), %r14                 # row bytes of A = m*8

    xorq    %r8, %r8                        # i = 0
    movq    %rcx, %r9                       # r9 = &B[i][0]

.Loop_i:
    cmpq    %rdi, %r8
    jge     .Ldone

    # k = i+1
    leaq    1(%r8), %r11
    leaq    (%r9,%r10), %r12                # r12 = &B[k][0]
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %r13             # r13 = &A[k*m + i]

.Loop_k:
    cmpq    %rdi, %r11
    jge     .Lscale

    vbroadcastsd (%r13), %ymm1              # a = A[k][i]
    xorq    %rax, %rax                      # j = 0
.Lj4:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Ljt
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r9,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    movq    %rbx, %rax
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %rax
    jge     .Ljdone
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r9,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ljdone:
    incq    %r11
    addq    %r10, %r12
    addq    %r14, %r13
    jmp     .Loop_k

.Lscale:
    xorq    %rax, %rax
.Ls4:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Lst
    vmulpd  (%r9,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    movq    %rbx, %rax
    jmp     .Ls4
.Lst:
    cmpq    %rsi, %rax
    jge     .Lsdone
    vmulsd  (%r9,%rax,8), %xmm14, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Lst
.Lsdone:
    incq    %r8
    addq    %r10, %r9
    jmp     .Loop_i

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
