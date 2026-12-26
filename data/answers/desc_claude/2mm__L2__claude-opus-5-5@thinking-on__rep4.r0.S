# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes D = alpha*A*B*C + beta*D in two passes:
#   pass 1: tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
#   pass 2: D[i][l]   = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
# Inner loops run over contiguous rows, 4 doubles per AVX op, with a scalar tail.
#
# Args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A
#       stack: B, C, D (at 56/64/72(%rsp) after the 6 pushes below)

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---------- pass 1: tmp = (alpha*A) * B ----------
        movq    56(%rsp), %rbx          # B base
        leaq    (,%rsi,8), %r15         # row stride of tmp and B (nj*8)
        leaq    (,%rdx,8), %rbp         # row stride of A (nk*8)
        movq    %r9, %r12               # rowA = A
        movq    %r8, %r11               # rowT = tmp
        movq    %r8, %r9                # keep tmp base for pass 2
        movq    %rsi, %r8
        andq    $-4, %r8                # r8 = nj rounded down to a multiple of 4
        xorq    %r10, %r10              # i = 0
.Li1:
        # zero row i of tmp
        vxorpd  %ymm3, %ymm3, %ymm3
        xorl    %eax, %eax
.Lz4:
        cmpq    %r8, %rax
        jae     .Lz1
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
.Lz1:
        cmpq    %rsi, %rax
        jae     .Lzd
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     .Lz1
.Lzd:
        xorq    %r13, %r13              # k = 0
        movq    %rbx, %r14              # rowB = B
.Lk1:
        vmulsd  (%r12,%r13,8), %xmm0, %xmm2     # a = alpha*A[i][k]
        vbroadcastsd %xmm2, %ymm2
        xorl    %eax, %eax              # j = 0
.Lj4:
        cmpq    %r8, %rax
        jae     .Lj1
        vmulpd  (%r14,%rax,8), %ymm2, %ymm3
        vaddpd  (%r11,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .Lj4
.Lj1:
        cmpq    %rsi, %rax
        jae     .Ljd
        vmulsd  (%r14,%rax,8), %xmm2, %xmm3
        vaddsd  (%r11,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     .Lj1
.Ljd:
        addq    %r15, %r14              # next row of B
        incq    %r13
        cmpq    %rdx, %r13
        jb      .Lk1

        addq    %r15, %r11              # next row of tmp
        addq    %rbp, %r12              # next row of A
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Li1

        # ---------- pass 2: D = beta*D + tmp * C ----------
        movq    64(%rsp), %rbx          # C base
        movq    72(%rsp), %r12          # rowD = D
        leaq    (,%rcx,8), %rbp         # row stride of C and D (nl*8)
        movq    %r9, %r11               # rowT = tmp
        movq    %rcx, %r8
        andq    $-4, %r8                # r8 = nl rounded down to a multiple of 4
        vbroadcastsd %xmm1, %ymm4       # beta in all 4 lanes
        xorq    %r10, %r10              # i = 0
.Li2:
        # scale row i of D by beta
        xorl    %eax, %eax
.Ls4:
        cmpq    %r8, %rax
        jae     .Ls1
        vmulpd  (%r12,%rax,8), %ymm4, %ymm3
        vmovupd %ymm3, (%r12,%rax,8)
        addq    $4, %rax
        jmp     .Ls4
.Ls1:
        cmpq    %rcx, %rax
        jae     .Lsd
        vmulsd  (%r12,%rax,8), %xmm1, %xmm3
        vmovsd  %xmm3, (%r12,%rax,8)
        incq    %rax
        jmp     .Ls1
.Lsd:
        xorq    %r13, %r13              # j = 0
        movq    %rbx, %r14              # rowC = C
.Lk2:
        vbroadcastsd (%r11,%r13,8), %ymm2       # t = tmp[i][j]
        xorl    %eax, %eax              # l = 0
.Ll4:
        cmpq    %r8, %rax
        jae     .Ll1
        vmulpd  (%r14,%rax,8), %ymm2, %ymm3
        vaddpd  (%r12,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r12,%rax,8)
        addq    $4, %rax
        jmp     .Ll4
.Ll1:
        cmpq    %rcx, %rax
        jae     .Lld
        vmulsd  (%r14,%rax,8), %xmm2, %xmm3
        vaddsd  (%r12,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r12,%rax,8)
        incq    %rax
        jmp     .Ll1
.Lld:
        addq    %rbp, %r14              # next row of C
        incq    %r13
        cmpq    %rsi, %r13
        jb      .Lk2

        addq    %r15, %r11              # next row of tmp
        addq    %rbp, %r12              # next row of D
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Li2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
