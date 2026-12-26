# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D (8/16/24(%rsp) at entry)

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
        # after 6 pushes: B=56(%rsp), C=64(%rsp), D=72(%rsp)

        vbroadcastsd %xmm0, %ymm2          # alpha
        vbroadcastsd %xmm1, %ymm3          # beta

        movq    56(%rsp), %r10             # B
        movq    %rsi, %r11
        subq    $3, %r11                   # nj-3 (vector bound)

        # ---------------- Part 1: tmp = alpha * A * B ----------------
        xorq    %r12, %r12                 # i
.Li1:
        movq    %r12, %r14
        imulq   %rsi, %r14
        leaq    (%r8,%r14,8), %r14         # trow = tmp + i*nj

        # zero trow
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
.Lz4:
        cmpq    %r11, %rax
        jge     .Lz1
        vmovupd %ymm0, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
.Lz1:
        cmpq    %rsi, %rax
        jge     .Lzd
        vmovsd  %xmm0, (%r14,%rax,8)
        incq    %rax
        jmp     .Lz1
.Lzd:
        movq    %r12, %r15
        imulq   %rdx, %r15
        leaq    (%r9,%r15,8), %r15         # arow = A + i*nk

        xorq    %r13, %r13                 # k
.Lk1:
        vbroadcastsd (%r15,%r13,8), %ymm4  # A[i][k]
        movq    %r13, %rbx
        imulq   %rsi, %rbx
        leaq    (%r10,%rbx,8), %rbx        # brow = B + k*nj
        xorq    %rax, %rax
.Lj4a:
        cmpq    %r11, %rax
        jge     .Lj1a
        vmulpd  (%rbx,%rax,8), %ymm4, %ymm5
        vaddpd  (%r14,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lj4a
.Lj1a:
        cmpq    %rsi, %rax
        jge     .Ljda
        vmulsd  (%rbx,%rax,8), %xmm4, %xmm5
        vaddsd  (%r14,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        jmp     .Lj1a
.Ljda:
        incq    %r13
        cmpq    %rdx, %r13
        jl      .Lk1

        # scale trow by alpha
        xorq    %rax, %rax
.Ls4a:
        cmpq    %r11, %rax
        jge     .Ls1a
        vmulpd  (%r14,%rax,8), %ymm2, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Ls4a
.Ls1a:
        cmpq    %rsi, %rax
        jge     .Lsda
        vmulsd  (%r14,%rax,8), %xmm2, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        jmp     .Ls1a
.Lsda:
        incq    %r12
        cmpq    %rdi, %r12
        jl      .Li1

        # ---------------- Part 2: D = beta*D + tmp * C ----------------
        movq    64(%rsp), %r10             # C
        movq    72(%rsp), %r9              # D
        movq    %rcx, %r11
        subq    $3, %r11                   # nl-3

        xorq    %r12, %r12                 # i
.Li2:
        movq    %r12, %r14
        imulq   %rcx, %r14
        leaq    (%r9,%r14,8), %r14         # drow = D + i*nl

        # scale drow by beta
        xorq    %rax, %rax
.Ls4b:
        cmpq    %r11, %rax
        jge     .Ls1b
        vmulpd  (%r14,%rax,8), %ymm3, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Ls4b
.Ls1b:
        cmpq    %rcx, %rax
        jge     .Lsdb
        vmulsd  (%r14,%rax,8), %xmm3, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        jmp     .Ls1b
.Lsdb:
        movq    %r12, %r15
        imulq   %rsi, %r15
        leaq    (%r8,%r15,8), %r15         # trow = tmp + i*nj

        xorq    %r13, %r13                 # k
.Lk2:
        vbroadcastsd (%r15,%r13,8), %ymm4  # tmp[i][k]
        movq    %r13, %rbx
        imulq   %rcx, %rbx
        leaq    (%r10,%rbx,8), %rbx        # crow = C + k*nl
        xorq    %rax, %rax
.Lj4b:
        cmpq    %r11, %rax
        jge     .Lj1b
        vmulpd  (%rbx,%rax,8), %ymm4, %ymm5
        vaddpd  (%r14,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lj4b
.Lj1b:
        cmpq    %rcx, %rax
        jge     .Ljdb
        vmulsd  (%rbx,%rax,8), %xmm4, %xmm5
        vaddsd  (%r14,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        jmp     .Lj1b
.Ljdb:
        incq    %r13
        cmpq    %rsi, %r13
        jl      .Lk2

        incq    %r12
        cmpq    %rdi, %r12
        jl      .Li2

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
