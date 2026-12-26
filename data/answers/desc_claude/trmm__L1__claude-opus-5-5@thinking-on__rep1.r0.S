    .text
    .globl  trmm
    .type   trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Rows are processed in increasing i. Row i reads only rows k > i,
# which have not been overwritten yet, so B can be updated in place.
trmm:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15        # alpha broadcast
    leaq    (,%rsi,8), %r13           # n*8 (row stride of B)
    leaq    (,%rdi,8), %r14           # m*8 (row stride of A)
    movq    %rsi, %r15
    andq    $-4, %r15                 # n rounded down to multiple of 4

    xorq    %r8, %r8                  # i = 0
    movq    %rcx, %r9                 # r9 = &B[i][0]
.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    leaq    1(%r8), %r10              # k = i+1
    # r11 = &A[(i+1)*m + i]
    movq    %r10, %rax
    imulq   %rdi, %rax
    addq    %r8, %rax
    leaq    (%rdx,%rax,8), %r11
    leaq    (%r9,%r13), %r12          # r12 = &B[i+1][0]

.Lk_loop:
    cmpq    %rdi, %r10
    jge     .Lscale

    vbroadcastsd (%r11), %ymm1        # a = A[k][i]
    xorq    %rax, %rax
.Lj_vec:
    cmpq    %r15, %rax
    jge     .Lj_tail
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r9,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec
.Lj_tail:
    cmpq    %rsi, %rax
    jge     .Lk_next
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r9,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Lj_tail
.Lk_next:
    addq    %r14, %r11
    addq    %r13, %r12
    incq    %r10
    jmp     .Lk_loop

.Lscale:
    xorq    %rax, %rax
.Ls_vec:
    cmpq    %r15, %rax
    jge     .Ls_tail
    vmulpd  (%r9,%rax,8), %ymm15, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Ls_vec
.Ls_tail:
    cmpq    %rsi, %rax
    jge     .Li_next
    vmulsd  (%r9,%rax,8), %xmm15, %xmm2
    vmovsd  %xmm2, (%r9,%rax,8)
    incq    %rax
    jmp     .Ls_tail

.Li_next:
    incq    %r8
    addq    %r13, %r9
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret
    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
