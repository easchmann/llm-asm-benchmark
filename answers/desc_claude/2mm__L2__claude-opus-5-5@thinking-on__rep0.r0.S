# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D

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
        pushq   %rcx                    # save nl at 0(%rsp)
        # B at 64(%rsp), C at 72(%rsp), D at 80(%rsp)

        vbroadcastsd %xmm0, %ymm14      # alpha
        vbroadcastsd %xmm1, %ymm15      # beta

        movq    64(%rsp), %r10          # B
        movq    %rsi, %rcx
        andq    $-4, %rcx               # nj & ~3

        # ---------------- Phase 1: tmp = alpha * A * B ----------------
        xorq    %r12, %r12              # i
.Li1:
        movq    %r12, %rax
        imulq   %rsi, %rax
        leaq    (%r8,%rax,8), %r13      # tmp row i
        movq    %r12, %rax
        imulq   %rdx, %rax
        leaq    (%r9,%rax,8), %r15      # A row i

        # zero tmp row
        xorq    %r14, %r14
.Lz1:
        movq    $0, (%r13,%r14,8)
        incq    %r14
        cmpq    %rsi, %r14
        jb      .Lz1

        xorq    %rbp, %rbp              # k
.Lk1:
        vmulsd  (%r15,%rbp,8), %xmm14, %xmm0
        vbroadcastsd %xmm0, %ymm2       # alpha*A[i][k]
        movq    %rbp, %rax
        imulq   %rsi, %rax
        leaq    (%r10,%rax,8), %rax     # B row k
        xorq    %r14, %r14              # j
.Ljv1:
        cmpq    %rcx, %r14
        jae     .Ljs1
        vmulpd  (%rax,%r14,8), %ymm2, %ymm3
        vaddpd  (%r13,%r14,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .Ljv1
.Ljs1:
        cmpq    %rsi, %r14
        jae     .Ljd1
        vmulsd  (%rax,%r14,8), %xmm2, %xmm3
        vaddsd  (%r13,%r14,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r13,%r14,8)
        incq    %r14
        jmp     .Ljs1
.Ljd1:
        incq    %rbp
        cmpq    %rdx, %rbp
        jb      .Lk1

        incq    %r12
        cmpq    %rdi, %r12
        jb      .Li1

        # ---------------- Phase 2: D = beta*D + tmp * C ----------------
        movq    0(%rsp), %rcx           # nl
        movq    72(%rsp), %r11          # C
        movq    80(%rsp), %rbx          # D
        movq    %rcx, %rdx
        andq    $-4, %rdx               # nl & ~3

        xorq    %r12, %r12              # i
.Li2:
        movq    %r12, %rax
        imulq   %rcx, %rax
        leaq    (%rbx,%rax,8), %r13     # D row i
        movq    %r12, %rax
        imulq   %rsi, %rax
        leaq    (%r8,%rax,8), %r15      # tmp row i

        # scale D row by beta
        xorq    %r14, %r14
.Lsv2:
        cmpq    %rdx, %r14
        jae     .Lss2
        vmulpd  (%r13,%r14,8), %ymm15, %ymm3
        vmovupd %ymm3, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .Lsv2
.Lss2:
        cmpq    %rcx, %r14
        jae     .Lsd2
        vmulsd  (%r13,%r14,8), %xmm15, %xmm3
        vmovsd  %xmm3, (%r13,%r14,8)
        incq    %r14
        jmp     .Lss2
.Lsd2:
        xorq    %rbp, %rbp              # j
.Lj2:
        vbroadcastsd (%r15,%rbp,8), %ymm2   # tmp[i][j]
        movq    %rbp, %rax
        imulq   %rcx, %rax
        leaq    (%r11,%rax,8), %rax     # C row j
        xorq    %r14, %r14              # l
.Llv2:
        cmpq    %rdx, %r14
        jae     .Lls2
        vmulpd  (%rax,%r14,8), %ymm2, %ymm3
        vaddpd  (%r13,%r14,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r13,%r14,8)
        addq    $4, %r14
        jmp     .Llv2
.Lls2:
        cmpq    %rcx, %r14
        jae     .Lld2
        vmulsd  (%rax,%r14,8), %xmm2, %xmm3
        vaddsd  (%r13,%r14,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r13,%r14,8)
        incq    %r14
        jmp     .Lls2
.Lld2:
        incq    %rbp
        cmpq    %rsi, %rbp
        jb      .Lj2

        incq    %r12
        cmpq    %rdi, %r12
        jb      .Li2

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
