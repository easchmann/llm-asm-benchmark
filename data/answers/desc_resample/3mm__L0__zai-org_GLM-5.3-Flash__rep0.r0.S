# mm3: E = A(ni x nk) * B(nk x nj); F = C(nj x nm) * D(nm x nl); G = E(ni x nj) * F(nj x nl)
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (no AVX-512, no FMA).

    .text
    .globl mm3

# ------------------------------------------------------------------
# MATMUL aptr, bptr, zptr, areg, breg, creg
#   Computes Z = X * Y where:
#     X = (aptr)  with areg rows and breg columns   (row of X starts at (aptr))
#     Y = (bptr)  with breg rows and creg columns
#     Z = (zptr)  with areg rows and creg columns
#   Clobbers: rax, rcx, rdx, rdi, r8-r11, rbx, rbp, r12-r15, ymm0-ymm2
# ------------------------------------------------------------------
.macro MATMUL aptr, bptr, zptr, areg, breg, creg
    movq    \areg, %r10             # r10 = number of output rows (a)
    movq    \breg, %r14             # r14 = K dimension (b)
    movq    \creg, %r13             # r13 = number of output columns (c)
    movq    \bptr, %r15             # r15 = base of Y
    movq    \aptr, %r11             # r11 = current row of X
    movq    \zptr, %r12             # r12 = current row of Z
    movq    %r14, %rbx
    shlq    $3, %rbx                # rbx = X row stride in bytes (b*8)
    movq    %r13, %rbp
    shlq    $3, %rbp                # rbp = Y/Z row stride in bytes (c*8)
.Lrow\@:
    movq    %r13, %rax              # rax = columns remaining
    xorl    %ecx, %ecx              # rcx = byte offset of j within row
.Ljvec\@:                           # ---- vectorized blocks of 4 columns ----
    cmpq    $4, %rax
    jl      .Ljrem\@
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for 4 output elements
    leaq    (%r15,%rcx), %rdx       # rdx = &Y[k, j]
    xorl    %edi, %edi              # rdi = k
.Lkvec\@:
    cmpq    %r14, %rdi
    jge     .Lkdone\@
    vbroadcastsd (%r11,%rdi,8), %ymm0   # X[i,k]
    vmulpd  (%rdx), %ymm0, %ymm1        # Y[k,j..j+3] * X[i,k]
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    %rbp, %rdx
    addq    $1, %rdi
    jmp     .Lkvec\@
.Lkdone\@:
    vmovupd %ymm2, (%r12,%rcx)
    addq    $32, %rcx
    subq    $4, %rax
    jmp     .Ljvec\@
.Ljrem\@:                           # ---- scalar remainder columns ----
    testq   %rax, %rax
    jle     .Ljrow\@
    vxorpd  %xmm2, %xmm2, %xmm2
    leaq    (%r15,%rcx), %rdx
    xorl    %edi, %edi
.Lkrem\@:
    cmpq    %r14, %rdi
    jge     .Lkremdone\@
    vmovsd  (%r11,%rdi,8), %xmm0    # X[i,k]
    vmulsd  (%rdx), %xmm0, %xmm0    # * Y[k,j]
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    %rbp, %rdx
    addq    $1, %rdi
    jmp     .Lkrem\@
.Lkremdone\@:
    vmovsd  %xmm2, (%r12,%rcx)
    addq    $8, %rcx
    subq    $1, %rax
    jmp     .Ljrem\@
.Ljrow\@:                           # advance to next row of X and Z
    movq    %r13, %r9
    shlq    $3, %r9
    addq    %r9, %r12
    addq    %rbx, %r11
    subq    $1, %r10
    jnz     .Lrow\@
.endm

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   stack: A B F C D G   (at entry: 8(%rsp),16,24,32,40,48)
mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx                    # rsp lowered by 48

    # Stash values needed later in the red zone (leaf function, rsp never moves)
    movq    %rdi, -8(%rsp)          # ni
    movq    %rsi, -16(%rsp)         # nj
    movq    %rdx, -24(%rsp)         # nk
    movq    %rcx, -32(%rsp)         # nl
    movq    %r8,  -40(%rsp)         # nm
    movq    %r9,  -48(%rsp)         # E

    # Stack args now at: A=56(%rsp) B=64 F=72 C=80 D=88 G=96

    # E = A * B : A is ni x nk, B is nk x nj, E is ni x nj
    MATMUL  56(%rsp), 64(%rsp), %r9, %rdi, %rdx, %rsi

    # F = C * D : C is nj x nm, D is nm x nl, F is nj x nl
    MATMUL  80(%rsp), 88(%rsp), 72(%rsp), -16(%rsp), -40(%rsp), -32(%rsp)

    # G = E * F : E is ni x nj, F is nj x nl, G is ni x nl
    MATMUL  -48(%rsp), 72(%rsp), 96(%rsp), -8(%rsp), -16(%rsp), -32(%rsp)

    vzeroupper
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
