# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# Generic matmul macro: Out(M x N) = X(M x K) * Y(K x N)
#   %r8 = M, %r9 = N, %r10 = K, %r11 = Out, %r12 = X, %r13 = Y
#   clobbers: rax, rbx, rcx, rdx, rbp, r14, r15, ymm1, ymm2

        .text

.macro MATMUL id
        xorq    %r14, %r14              # i = 0
        movq    %r9, %rbp
        andq    $-4, %rbp               # N rounded down to multiple of 4
        movq    %r11, %rcx              # out row ptr
        movq    %r12, %rdx              # X row ptr
.Li\id:
        cmpq    %r8, %r14
        jge     .Ldone\id
        # zero output row
        xorq    %rax, %rax
.Lz\id:
        cmpq    %r9, %rax
        jge     .Lzd\id
        movq    $0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lz\id
.Lzd\id:
        xorq    %r15, %r15              # k = 0
        movq    %r13, %rbx              # Y row ptr
.Lk\id:
        cmpq    %r10, %r15
        jge     .Lkd\id
        vbroadcastsd (%rdx,%r15,8), %ymm1
        xorq    %rax, %rax              # j = 0
.Lj4\id:
        cmpq    %rbp, %rax
        jge     .Lj1\id
        vmulpd  (%rbx,%rax,8), %ymm1, %ymm2
        vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lj4\id
.Lj1\id:
        cmpq    %r9, %rax
        jge     .Ljd\id
        vmulsd  (%rbx,%rax,8), %xmm1, %xmm2
        vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lj1\id
.Ljd\id:
        leaq    (%rbx,%r9,8), %rbx      # next Y row
        incq    %r15
        jmp     .Lk\id
.Lkd\id:
        leaq    (%rcx,%r9,8), %rcx      # next out row
        leaq    (%rdx,%r10,8), %rdx     # next X row
        incq    %r14
        jmp     .Li\id
.Ldone\id:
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
        # save register args
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8, 32(%rsp)           # nm
        movq    %r9, 40(%rsp)           # E
        # stack args: A=104, B=112, F=120, C=128, D=136, G=144

        # E = A * B : M=ni, N=nj, K=nk
        movq    0(%rsp), %r8
        movq    8(%rsp), %r9
        movq    16(%rsp), %r10
        movq    40(%rsp), %r11
        movq    104(%rsp), %r12
        movq    112(%rsp), %r13
        MATMUL  1

        # F = C * D : M=nj, N=nl, K=nm
        movq    8(%rsp), %r8
        movq    24(%rsp), %r9
        movq    32(%rsp), %r10
        movq    120(%rsp), %r11
        movq    128(%rsp), %r12
        movq    136(%rsp), %r13
        MATMUL  2

        # G = E * F : M=ni, N=nl, K=nj
        movq    0(%rsp), %r8
        movq    24(%rsp), %r9
        movq    8(%rsp), %r10
        movq    144(%rsp), %r11
        movq    40(%rsp), %r12
        movq    120(%rsp), %r13
        MATMUL  3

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
