# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Row i of B depends only on rows k > i, and those rows are not yet
# modified when row i is processed. So row i is updated as:
#     B[i,:] += A[k,i] * B[k,:]   for k = i+1 .. m-1, in order
#     B[i,:] *= alpha
# A separate multiply and add (no FMA) keeps the rounding the same
# as the reference loop.

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        vbroadcastsd %xmm0, %ymm0           # ymm0 = alpha in all lanes

        leaq    0(,%rsi,8), %r8             # r8  = n*8 (row stride of B)
        leaq    0(,%rdi,8), %r13            # r13 = m*8 (row stride of A)
        leaq    -4(%rsi), %rbx              # rbx = n-4 (vector loop limit)

        xorq    %r9, %r9                    # i = 0
        movq    %rcx, %r10                  # r10 = &B[i*n]

.Li:
        leaq    1(%r9), %r14                # k = i+1
        leaq    (%r10,%r8), %r11            # r11 = &B[k*n]
        movq    %r14, %rax
        imulq   %r13, %rax                  # k*m*8
        leaq    (%rdx,%rax), %r12
        leaq    (%r12,%r9,8), %r12          # r12 = &A[k*m+i]

.Lk:
        cmpq    %rdi, %r14
        jge     .Lscale
        vbroadcastsd (%r12), %ymm1          # a = A[k*m+i]
        xorl    %eax, %eax                  # j = 0
.Lj4:
        cmpq    %rbx, %rax
        jg      .Ljtail
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r10,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r10,%rax,8)
        addq    $4, %rax
        jmp     .Lj4
.Ljtail:
        cmpq    %rsi, %rax
        jge     .Lknext
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r10,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rax,8)
        incq    %rax
        jmp     .Ljtail
.Lknext:
        incq    %r14
        addq    %r8, %r11
        addq    %r13, %r12
        jmp     .Lk

.Lscale:
        xorl    %eax, %eax
.Ls4:
        cmpq    %rbx, %rax
        jg      .Lstail
        vmulpd  (%r10,%rax,8), %ymm0, %ymm2
        vmovupd %ymm2, (%r10,%rax,8)
        addq    $4, %rax
        jmp     .Ls4
.Lstail:
        cmpq    %rsi, %rax
        jge     .Linext
        vmulsd  (%r10,%rax,8), %xmm0, %xmm2
        vmovsd  %xmm2, (%r10,%rax,8)
        incq    %rax
        jmp     .Lstail

.Linext:
        addq    %r8, %r10
        incq    %r9
        cmpq    %rdi, %r9
        jl      .Li

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
