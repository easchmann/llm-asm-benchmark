# --------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# GNU as, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
# Uses AVX2 (256-bit packed doubles), no AVX-512, no external calls.
#
# The function performs three row-major matrix multiplications:
#        E = A (ni x nk) * B (nk x nj)
#        F = C (nj x nm) * D (nm x nl)
#        G = E (ni x nj) * F (nj x nl)
# and is written as a small kernel:
#        Z (rows x cols) = X (rows x inner) * Y (inner x cols)
# --------------------------------------------------------------------------

        .text
        .globl  mm3
        .type   mm3, @function

mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp              # local copy of the arguments

        # ---- register arguments ----
        movq    %rdi,   0(%rsp)         # ni
        movq    %rsi,   8(%rsp)         # nj
        movq    %rdx,  16(%rsp)         # nk
        movq    %rcx,  24(%rsp)         # nl
        movq    %r8,   32(%rsp)         # nm
        movq    %r9,   40(%rsp)         # E
        # ---- stack arguments (A,B,F,C,D,G live above the frame) ----
        movq    160(%rsp), %rax         # A
        movq    %rax,  48(%rsp)
        movq    168(%rsp), %rax         # B
        movq    %rax,  56(%rsp)
        movq    176(%rsp), %rax         # F
        movq    %rax,  64(%rsp)
        movq    184(%rsp), %rax         # C
        movq    %rax,  72(%rsp)
        movq    192(%rsp), %rax         # D
        movq    %rax,  80(%rsp)
        movq    200(%rsp), %rax         # G
        movq    %rax,  88(%rsp)

        # ================= 1)  E = A * B =================
        xorq    %r10, %r10              # stage counter
        movq     0(%rsp), %r12          # rows  = ni
        movq    48(%rsp), %r13          # X     = A
        movq    16(%rsp), %r14          # inner = nk
        movq    56(%rsp), %r15          # Y     = B
        movq     8(%rsp), %rbx          # cols  = nj
        movq    40(%rsp), %rbp          # Z     = E
        jmp     Lmatmul

Lstage2:
        # ================= 2)  F = C * D =================
        movq    $1, %r10
        movq     8(%rsp), %r12          # rows  = nj
        movq    72(%rsp), %r13          # X     = C
        movq    32(%rsp), %r14          # inner = nm
        movq    80(%rsp), %r15          # Y     = D
        movq    24(%rsp), %rbx          # cols  = nl
        movq    64(%rsp), %rbp          # Z     = F
        jmp     Lmatmul

Lstage3:
        # ================= 3)  G = E * F =================
        movq    $2, %r10
        movq     0(%rsp), %r12          # rows  = ni
        movq    40(%rsp), %r13          # X     = E
        movq     8(%rsp), %r14          # inner = nj
        movq    64(%rsp), %r15          # Y     = F
        movq    24(%rsp), %rbx          # cols  = nl
        movq    88(%rsp), %rbp          # Z     = G
        jmp     Lmatmul

Lfinish:
        vzeroupper
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

# --------------------------------------------------------------------------
# kernel:  Z[rbp] (r12 rows x rbx cols) = X[r13] (r12 x r14) * Y[r15] (r14 x rbx)
#          r10 selects the next stage
#
#   rcx = &X[i][0]      (fixed for a row)
#   rdx = &Z[i][j]      (advances with the column block)
#   r9  = &Y[0][j]      (advances with the column block)
#   rdi = columns still to do
# --------------------------------------------------------------------------
        .p2align 4
Lmatmul:
        testq   %r12, %r12
        jz      Ldispatch

Lrow:
        movq    %r13, %rcx
        movq    %rbp, %rdx
        movq    %r15, %r9
        movq    %rbx, %rdi

        .p2align 4
# ---- 16 columns at a time (4 accumulators) ----
Lcol16:
        cmpq    $16, %rdi
        jb      Lcol4
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r9, %rsi
        movq    %rcx, %rax
        movq    %r14, %r8
        testq   %r8, %r8
        jz      Lc16store

        .p2align 4
Lk16:
        vbroadcastsd (%rax), %ymm8              # b = X[i][k]
        vmulpd  0(%rsi), %ymm8, %ymm4           # t = b * Y[k][j..j+3]
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  32(%rsi), %ymm8, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  64(%rsi), %ymm8, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  96(%rsi), %ymm8, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $8, %rax
        leaq    (%rsi,%rbx,8), %rsi
        decq    %r8
        jnz     Lk16

Lc16store:
        vmovupd %ymm0, 0(%rdx)
        vmovupd %ymm1, 32(%rdx)
        vmovupd %ymm2, 64(%rdx)
        vmovupd %ymm3, 96(%rdx)
        addq    $128, %rdx
        addq    $128, %r9
        subq    $16, %rdi
        jmp     Lcol16

# ---- 4 columns at a time ----
Lcol4:
        cmpq    $4, %rdi
        jb      Lcol1
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r9, %rsi
        movq    %rcx, %rax
        movq    %r14, %r8
        testq   %r8, %r8
        jz      Lc4store

        .p2align 4
Lk4:
        vbroadcastsd (%rax), %ymm8
        vmulpd  (%rsi), %ymm8, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%rsi,%rbx,8), %rsi
        decq    %r8
        jnz     Lk4

Lc4store:
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %r9
        subq    $4, %rdi
        jmp     Lcol4

# ---- remaining 1..3 columns, scalar ----
Lcol1:
        testq   %rdi, %rdi
        jz      Lrowend

        .p2align 4
Lcol1loop:
        vxorpd  %xmm6, %xmm6, %xmm6             # acc = 0.0
        movq    %r9, %rsi
        movq    %rcx, %rax
        movq    %r14, %r8
        testq   %r8, %r8
        jz      Lc1store

Lk1:
        vmovsd  (%rax), %xmm7
        vmulsd  (%rsi), %xmm7, %xmm7            # acc += X[i][k]*Y[k][j]
        vaddsd  %xmm7, %xmm6, %xmm6
        addq    $8, %rax
        leaq    (%rsi,%rbx,8), %rsi
        decq    %r8
        jnz     Lk1

Lc1store:
        vmovsd  %xmm6, (%rdx)
        addq    $8, %rdx
        addq    $8, %r9
        decq    %rdi
        jnz     Lcol1loop

# ---- next row ----
Lrowend:
        leaq    (%r13,%r14,8), %r13             # X row pointer
        leaq    (%rbp,%rbx,8), %rbp             # Z row pointer
        decq    %r12
        jnz     Lrow

# ---- stage dispatch (no indirect branches) ----
Ldispatch:
        testq   %r10, %r10
        jz      Lstage2
        cmpq    $1, %r10
        je      Lstage3
        jmp     Lfinish

        .size   mm3, .-mm3
