# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# A is m x m (row-major), unit lower triangular (diagonal treated as 1).
# B is m x n (row-major), updated in place:
#   for i:
#     for k = i+1 .. m-1:
#       B[i,:] += A[k,i] * B[k,:]
#     B[i,:] *= alpha

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %r12
        movq    %rsi, %r12
        andq    $-4, %r12               # r12 = n rounded down to multiple of 4

        xorl    %r8d, %r8d              # i = 0
.Li_loop:
        cmpq    %rdi, %r8
        jge     .Ldone

        movq    %r8, %rax
        imulq   %rsi, %rax              # i*n
        leaq    (%rcx,%rax,8), %r9      # r9 = &B[i*n] (row i of B)

        leaq    1(%r8), %r10            # k = i+1
.Lk_loop:
        cmpq    %rdi, %r10
        jge     .Lscale

        # a = A[k*m + i]
        movq    %r10, %rax
        imulq   %rdi, %rax              # k*m
        addq    %r8, %rax               # k*m + i
        vmovsd  (%rdx,%rax,8), %xmm1
        vbroadcastsd %xmm1, %ymm1       # ymm1 = {a,a,a,a}

        movq    %r10, %rax
        imulq   %rsi, %rax              # k*n
        leaq    (%rcx,%rax,8), %r11     # r11 = &B[k*n] (row k of B)

        # B[i,j] += a * B[k,j], vectorized by 4
        xorl    %eax, %eax              # j = 0
.Lj_vec:
        cmpq    %r12, %rax
        jae     .Lj_tail
        vmovupd (%r11,%rax,8), %ymm2    # B[k][j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2     # a * B[k][..]
        vmovupd (%r9,%rax,8), %ymm3     # B[i][j..j+3]
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r9,%rax,8)
        addq    $4, %rax
        jmp     .Lj_vec
.Lj_tail:
        cmpq    %rsi, %rax
        jae     .Lk_next
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%r9,%rax,8), %xmm3
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9,%rax,8)
        addq    $1, %rax
        jmp     .Lj_tail
.Lk_next:
        addq    $1, %r10
        jmp     .Lk_loop

.Lscale:
        vbroadcastsd %xmm0, %ymm1       # ymm1 = {alpha,alpha,alpha,alpha}
        xorl    %eax, %eax              # j = 0
.Ls_vec:
        cmpq    %r12, %rax
        jae     .Ls_tail
        vmovupd (%r9,%rax,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r9,%rax,8)
        addq    $4, %rax
        jmp     .Ls_vec
.Ls_tail:
        cmpq    %rsi, %rax
        jae     .Li_next
        vmovsd  (%r9,%rax,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%rax,8)
        addq    $1, %rax
        jmp     .Ls_tail
.Li_next:
        addq    $1, %r8
        jmp     .Li_loop

.Ldone:
        vzeroupper
        popq    %r12
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
