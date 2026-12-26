# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# E = A * B   (ni x nj)
# F = C * D   (nj x nl)
# G = E * F   (ni x nl)

        .text

# MATMUL computes Cm[M x N] = Am[M x K] * Bm[K x N].
# Inputs: r8 = M, r9 = N, r10 = K, r11 = Am, r12 = Bm, r13 = Cm.
# Clobbers: rax, rbx, rcx, rdx, r14, r11, r13, ymm0-ymm2.
        .macro MATMUL
        xorl    %eax, %eax                  # i = 0
.Li\@:
        cmpq    %r8, %rax
        jge     .Ldone\@

        # Zero row i of Cm.
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %ecx, %ecx
.Lz4\@:
        leaq    4(%rcx), %r14
        cmpq    %r9, %r14
        jg      .Lz1\@
        vmovupd %ymm0, (%r13,%rcx,8)
        movq    %r14, %rcx
        jmp     .Lz4\@
.Lz1\@:
        cmpq    %r9, %rcx
        jge     .Lzend\@
        vmovsd  %xmm0, (%r13,%rcx,8)
        incq    %rcx
        jmp     .Lz1\@
.Lzend\@:

        xorl    %ebx, %ebx                  # k = 0
        movq    %r12, %rdx                  # rdx = &Bm[k][0]
.Lk\@:
        cmpq    %r10, %rbx
        jge     .Lkdone\@
        vbroadcastsd (%r11,%rbx,8), %ymm1   # a = Am[i][k]
        xorl    %ecx, %ecx                  # j = 0
.Lv\@:
        leaq    4(%rcx), %r14
        cmpq    %r9, %r14
        jg      .Lt\@
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm2
        vaddpd  (%r13,%rcx,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rcx,8)
        movq    %r14, %rcx
        jmp     .Lv\@
.Lt\@:
        cmpq    %r9, %rcx
        jge     .Lkn\@
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm2
        vaddsd  (%r13,%rcx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rcx,8)
        incq    %rcx
        jmp     .Lt\@
.Lkn\@:
        leaq    (%rdx,%r9,8), %rdx
        incq    %rbx
        jmp     .Lk\@
.Lkdone\@:
        leaq    (%r11,%r10,8), %r11         # next row of Am
        leaq    (%r13,%r9,8), %r13          # next row of Cm
        incq    %rax
        jmp     .Li\@
.Ldone\@:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        movq    %rdi, 0(%rsp)               # ni
        movq    %rsi, 8(%rsp)               # nj
        movq    %rdx, 16(%rsp)              # nk
        movq    %rcx, 24(%rsp)              # nl
        movq    %r8, 32(%rsp)               # nm
        movq    %r9, 40(%rsp)               # E
        # Stack args: A=104, B=112, F=120, C=128, D=136, G=144

        # E = A * B : M=ni, N=nj, K=nk
        movq    0(%rsp), %r8
        movq    8(%rsp), %r9
        movq    16(%rsp), %r10
        movq    104(%rsp), %r11
        movq    112(%rsp), %r12
        movq    40(%rsp), %r13
        MATMUL

        # F = C * D : M=nj, N=nl, K=nm
        movq    8(%rsp), %r8
        movq    24(%rsp), %r9
        movq    32(%rsp), %r10
        movq    128(%rsp), %r11
        movq    136(%rsp), %r12
        movq    120(%rsp), %r13
        MATMUL

        # G = E * F : M=ni, N=nl, K=nj
        movq    0(%rsp), %r8
        movq    24(%rsp), %r9
        movq    8(%rsp), %r10
        movq    40(%rsp), %r11
        movq    120(%rsp), %r12
        movq    144(%rsp), %r13
        MATMUL

        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
