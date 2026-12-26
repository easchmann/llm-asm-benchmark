# void trmm(long m, long n, double alpha, const double *A, double *B)
# Arguments (System V): rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Each row i of B depends only on rows k > i, which are still unmodified
# when row i is processed (rows are handled in increasing i). So for each i:
#     for k = i+1 .. m-1:  B[i,:] += A[k*m+i] * B[k,:]
#     B[i,:] *= alpha
# Each element still accumulates its terms in increasing k order.
# Separate multiply and add are used (no FMA), so rounding matches the C loop.

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        vbroadcastsd %xmm0, %ymm15          # alpha in all 4 lanes
        leaq    (,%rsi,8), %rbx             # row stride of B in bytes (n*8)
        leaq    (,%rdi,8), %r14             # row stride of A in bytes (m*8)
        movq    %rsi, %r12
        andq    $-4, %r12                   # n rounded down to a multiple of 4
        xorq    %r8, %r8                    # i = 0
        movq    %rcx, %r10                  # r10 = &B[i*n]
                                            # rdx  = &A[i*m + i] (diagonal pointer)
.Li:
        leaq    1(%r8), %r9                 # k = i + 1
        leaq    (%r10,%rbx), %r11           # r11 = &B[k*n]
        leaq    (%rdx,%r14), %r13           # r13 = &A[k*m + i]
.Lk:
        cmpq    %rdi, %r9
        jge     .Lscale
        vbroadcastsd (%r13), %ymm1          # a = A[k*m + i]
        xorq    %rax, %rax                  # j = 0
.Lj4:
        cmpq    %r12, %rax
        jge     .Ljt
        vmulpd  (%r11,%rax,8), %ymm1, %ymm2
        vaddpd  (%r10,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r10,%rax,8)
        addq    $4, %rax
        jmp     .Lj4
.Ljt:
        cmpq    %rsi, %rax
        jge     .Lknext
        vmulsd  (%r11,%rax,8), %xmm1, %xmm2
        vaddsd  (%r10,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rax,8)
        incq    %rax
        jmp     .Ljt
.Lknext:
        addq    %rbx, %r11                  # next row of B
        addq    %r14, %r13                  # next row of A, same column
        incq    %r9
        jmp     .Lk

.Lscale:
        xorq    %rax, %rax
.Ls4:
        cmpq    %r12, %rax
        jge     .Lst
        vmulpd  (%r10,%rax,8), %ymm15, %ymm2
        vmovupd %ymm2, (%r10,%rax,8)
        addq    $4, %rax
        jmp     .Ls4
.Lst:
        cmpq    %rsi, %rax
        jge     .Lnexti
        vmulsd  (%r10,%rax,8), %xmm15, %xmm2
        vmovsd  %xmm2, (%r10,%rax,8)
        incq    %rax
        jmp     .Lst

.Lnexti:
        addq    %rbx, %r10                  # next row of B
        leaq    8(%rdx,%r14), %rdx          # next diagonal entry of A
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Li

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
