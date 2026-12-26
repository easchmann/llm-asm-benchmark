# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D
#
# Phase 1: tmp[i][:] = sum_k (alpha*A[i][k]) * B[k][:]
# Phase 2: D[i][:]   = beta*D[i][:] + sum_j tmp[i][j] * C[j][:]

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

        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %rax          # D

        vbroadcastsd %xmm0, %ymm0       # alpha
        vbroadcastsd %xmm1, %ymm1       # beta
        vxorpd  %ymm5, %ymm5, %ymm5     # zero

        movq    %r8, %r13               # tmp row pointer
        movq    %r9, %r15               # A row pointer
        movq    %r8, %r9                # keep tmp base in r9; r8 = scratch
        xorl    %ebx, %ebx              # i = 0

# ---------------- Phase 1 ----------------
.L1i:
        # zero tmp row
        xorl    %r12d, %r12d
.Lz4:
        leaq    4(%r12), %r8
        cmpq    %rsi, %r8
        jg      .Lzt
        vmovupd %ymm5, (%r13,%r12,8)
        movq    %r8, %r12
        jmp     .Lz4
.Lzt:
        cmpq    %rsi, %r12
        jge     .Lzd
        vmovsd  %xmm5, (%r13,%r12,8)
        incq    %r12
        jmp     .Lzt
.Lzd:
        movq    %r10, %r14              # B row pointer
        xorl    %ebp, %ebp              # k = 0
.L1k:
        vmulsd  (%r15,%rbp,8), %xmm0, %xmm2
        vbroadcastsd %xmm2, %ymm2       # a = alpha*A[i][k]
        xorl    %r12d, %r12d            # j = 0
.L1j4:
        leaq    4(%r12), %r8
        cmpq    %rsi, %r8
        jg      .L1jt
        vmulpd  (%r14,%r12,8), %ymm2, %ymm3
        vaddpd  (%r13,%r12,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r13,%r12,8)
        movq    %r8, %r12
        jmp     .L1j4
.L1jt:
        cmpq    %rsi, %r12
        jge     .L1jd
        vmulsd  (%r14,%r12,8), %xmm2, %xmm3
        vaddsd  (%r13,%r12,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r13,%r12,8)
        incq    %r12
        jmp     .L1jt
.L1jd:
        leaq    (%r14,%rsi,8), %r14
        incq    %rbp
        cmpq    %rdx, %rbp
        jl      .L1k

        leaq    (%r13,%rsi,8), %r13
        leaq    (%r15,%rdx,8), %r15
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .L1i

# ---------------- Phase 2 ----------------
        movq    %rax, %r13              # D row pointer
        movq    %r9, %r15               # tmp row pointer
        xorl    %ebx, %ebx              # i = 0
.L2i:
        # D row *= beta
        xorl    %r12d, %r12d
.Ls4:
        leaq    4(%r12), %r8
        cmpq    %rcx, %r8
        jg      .Lst
        vmulpd  (%r13,%r12,8), %ymm1, %ymm3
        vmovupd %ymm3, (%r13,%r12,8)
        movq    %r8, %r12
        jmp     .Ls4
.Lst:
        cmpq    %rcx, %r12
        jge     .Lsd
        vmulsd  (%r13,%r12,8), %xmm1, %xmm3
        vmovsd  %xmm3, (%r13,%r12,8)
        incq    %r12
        jmp     .Lst
.Lsd:
        movq    %r11, %r14              # C row pointer
        xorl    %ebp, %ebp              # j = 0
.L2j:
        vbroadcastsd (%r15,%rbp,8), %ymm2   # t = tmp[i][j]
        xorl    %r12d, %r12d            # l = 0
.L2l4:
        leaq    4(%r12), %r8
        cmpq    %rcx, %r8
        jg      .L2lt
        vmulpd  (%r14,%r12,8), %ymm2, %ymm3
        vaddpd  (%r13,%r12,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r13,%r12,8)
        movq    %r8, %r12
        jmp     .L2l4
.L2lt:
        cmpq    %rcx, %r12
        jge     .L2ld
        vmulsd  (%r14,%r12,8), %xmm2, %xmm3
        vaddsd  (%r13,%r12,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r13,%r12,8)
        incq    %r12
        jmp     .L2lt
.L2ld:
        leaq    (%r14,%rcx,8), %r14
        incq    %rbp
        cmpq    %rsi, %rbp
        jl      .L2j

        leaq    (%r13,%rcx,8), %r13
        leaq    (%r15,%rsi,8), %r15
        incq    %rbx
        cmpq    %rdi, %rbx
        jl      .L2i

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
