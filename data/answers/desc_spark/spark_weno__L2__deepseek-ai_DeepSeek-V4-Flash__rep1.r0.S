.text
.globl spark_weno

# spark_weno(long n, const double *q, const double *flat,
#            double smalldens, double smallpres,
#            double *qm, double *qp)
# Uses AVX2, assumes q has 7*(n+4) doubles.

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $184, %rsp          # local storage

    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # flat
    movsd   %xmm0, -32(%rbp)    # smalldens
    movsd   %xmm1, -40(%rbp)    # smallpres
    movq    %rcx, -48(%rbp)     # qm
    movq    %r8,  -56(%rbp)     # qp

    # Load constants
    movsd   .Lsmall, %xmm10     # 1e-36
    movsd   .Lone3, %xmm11      # 1/3
    movsd   .Lfive6, %xmm12     # 5/6
    movsd   .Lseven6, %xmm13    # 7/6
    movsd   .Leleven6, %xmm14   # 11/6
    movsd   .Lmone6, %xmm15     # -1/6
    movsd   .L13_12, %xmm9      # 13/12
    movsd   .Lone4, %xmm8       # 1/4
    movsd   .L0_1, %xmm7        # 0.1
    movsd   .L0_6, %xmm6        # 0.6
    movsd   .L0_3, %xmm5        # 0.3

    # Loop over cells i = 0..n-1
    xorl    %r12d, %r12d        # i = 0
    movq    -8(%rbp), %r13      # n

.Lloop_i:
    cmpq    %r13, %r12
    jge     .Ldone

    # base pointer for q cell i: q + 7*(i+2)
    movq    -16(%rbp), %rax
    leaq    (%rax,%r12,8), %rax   # rax = q + 8*i  (but need 7*(i+2))
    movq    %r12, %rcx
    leaq    (%rcx,%rcx,2), %rcx   # 3*i
    addq    $2, %rcx              # i+2
    leaq    (%rax,%rcx,8), %r8    # wrong; better: compute base = q + 7*(i+2)*8
    # Actually redo:
    movq    -16(%rbp), %rax
    movq    %r12, %rcx
    imulq   $7, %rcx, %rcx
    addq    $14, %rcx             # 7*(i+2)
    leaq    (%rax,%rcx,8), %rbx   # rbx = &q[7*(i+2)]

    # Loop over 7 variables v = 0..6
    xorl    %r14d, %r14d

.Lloop_v:
    cmpl    $7, %r14d
    jge     .Lnext_i

    # indices for q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}: offsets -14,-7,0,7,14 doubles
    movsd   -112(%rbx), %xmm0    # q_{i-2}
    movsd   -56(%rbx), %xmm1     # q_{i-1}
    movsd   0(%rbx), %xmm2       # q_i
    movsd   56(%rbx), %xmm3      # q_{i+1}
    movsd   112(%rbx), %xmm4     # q_{i+2}

    # ==== Calculate beta1..beta3 ====
    # beta1 = 13/12 * (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 * (q_{i-2} - 4 q_{i-1} + 3 q_i)^2
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5         # q_{i-2} - 2 q_{i-1}
    addsd   %xmm2, %xmm5         # + q_i
    mulsd   %xmm5, %xmm5         # ^2
    mulsd   %xmm9, %xmm5         # *13/12
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm0# error here? We need 4*q_{i-1}
