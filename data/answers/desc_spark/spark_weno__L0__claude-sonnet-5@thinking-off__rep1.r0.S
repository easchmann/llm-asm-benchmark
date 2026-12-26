# spark_weno: x86-64 SysV ABI, scalar SSE2 implementation
#
# void spark_weno(long n, const double *q, const double *flat,
#                  double smalldens, double smallpres,
#                  double *qm, double *qp)

.text
.globl spark_weno
.type spark_weno,@function
spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone_noframe

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack scratch frame (after pushes, rsp is 8 mod 16; 72 keeps it aligned appropriately
    # for our purposes since we only use movsd, no call is made).
    subq    $72, %rsp
    movsd   %xmm0, 0(%rsp)      # smalldens
    movsd   %xmm1, 8(%rsp)      # smallpres

    movq    %rsi, %rbx          # q
    movq    %rdx, %r12          # flat
    movq    %rcx, %r13          # qm
    movq    %r8,  %r14          # qp
    movq    %rdi, %r15          # n

    xorq    %r9, %r9            # i

.Lcell_loop:
    movsd   (%r12,%r9,8), %xmm15     # f
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14           # 1-f

    movq    %r9, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    leaq    (%rbx,%rax), %r10         # ptr to s2 cell

    xorq    %rcx, %rcx

.Lvar_loop:
    movq    %rcx, %rdx
    shlq    $3, %rdx
    movsd   -112(%r10,%rdx), %xmm0    # s0
    movsd   -56(%r10,%rdx), %xmm1     # s1
    movsd   (%r10,%rdx), %xmm2        # s2
    movsd   56(%r10,%rdx), %xmm3      # s3
    movsd   112(%r10,%rdx), %xmm4     # s4

    # b1
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5              # t
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lthree(%rip), %xmm7
    addsd   %xmm7, %xmm6               # u
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 16(%rsp)

    # b2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 24(%rsp)

    # b3
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lthree(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lfour(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc1312(%rip), %xmm5
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 32(%rsp)

    movsd   16(%rsp), %xmm10    # b1
    movsd   24(%rsp), %xmm11    # b2
    movsd   32(%rsp), %xmm12    # b3

    movsd   %xmm10, %xmm13
    subsd   %xmm12, %xmm13
    movsd   .Lmaskabs(%rip), %xmm9
    andpd   %xmm9, %xmm13        # tau

    movsd   %xmm10, %xmm5
    addsd   .Leps(%rip), %xmm5
    movsd   %xmm13, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, %xmm10         # b1'

    movsd   %xmm11, %xmm5
    addsd   .Leps(%rip), %xmm5
    movsd   %xmm13, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, %xmm11         # b2'

    movsd   %xmm12, %xmm5
    addsd   .Leps(%rip), %xmm5
    movsd   %xmm13, %xmm6
    divsd   %xmm5, %xmm6
    addsd   .Lone(%rip), %xmm6
    movsd   %xmm6, %xmm12         # b3'

    movsd   %xmm0, 56(%rsp)       # save s0
    movsd   %xmm1, 64(%rsp)       # save s1

    # ---- up ----
    movsd   %xmm10, %xmm5
    mulsd   .Lw01(%rip), %xmm5
    movsd   %xmm11, %xmm6
    mulsd   .Lw06(%rip), %xmm6
    movsd   %xmm12, %xmm7
    mulsd   .Lw03(%rip), %xmm7
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   .Lone(%rip), %xmm9
    divsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm5
    mulsd   %xmm9, %xmm6
    mulsd   %xmm9, %xmm7

    movsd   56(%rsp), %xmm0
    movsd   %xmm0, %xmm13
    mulsd   .Lc2_6(%rip), %xmm13
    movsd   64(%rsp), %xmm1
    movsd   %xmm1, %xmm0
    mulsd   .Lcm7_6(%rip), %xmm0
    addsd   %xmm0, %xmm13
    movsd   %xmm2, %xmm0
    mulsd   .Lc11_6(%rip), %xmm0
    addsd   %xmm0, %xmm13
    mulsd   %xmm13, %xmm5

    movsd   %xmm1, %xmm0
    mulsd   .Lcm1_6(%rip), %xmm0
    movsd   %xmm2, %xmm13
    mulsd   .Lc5_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    movsd   %xmm3, %xmm13
    mulsd   .Lc2_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    mulsd   %xmm0, %xmm6

    movsd   %xmm2, %xmm0
    mulsd   .Lc2_6(%rip), %xmm0
    movsd   %xmm3, %xmm13
    mulsd   .Lc5_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    movsd   %xmm4, %xmm13
    mulsd   .Lcm1_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    mulsd   %xmm0, %xmm7

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, 40(%rsp)

    # ---- um ----
    movsd   %xmm10, %xmm5
    mulsd   .Lw03(%rip), %xmm5
    movsd   %xmm11, %xmm6
    mulsd   .Lw06(%rip), %xmm6
    movsd   %xmm12, %xmm7
    mulsd   .Lw01(%rip), %xmm7
    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   .Lone(%rip), %xmm9
    divsd   %xmm8, %xmm9
    mulsd   %xmm9, %xmm5
    mulsd   %xmm9, %xmm6
    mulsd   %xmm9, %xmm7

    movsd   56(%rsp), %xmm0
    movsd   %xmm0, %xmm13
    mulsd   .Lcm1_6(%rip), %xmm13
    movsd   64(%rsp), %xmm1
    movsd   %xmm1, %xmm0
    mulsd   .Lc5_6(%rip), %xmm0
    addsd   %xmm0, %xmm13
    movsd   %xmm2, %xmm0
    mulsd   .Lc2_6(%rip), %xmm0
    addsd   %xmm0, %xmm13
    mulsd   %xmm13, %xmm5

    movsd   %xmm1, %xmm0
    mulsd   .Lc2_6(%rip), %xmm0
    movsd   %xmm2, %xmm13
    mulsd   .Lc5_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    movsd   %xmm3, %xmm13
    mulsd   .Lcm1_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    mulsd   %xmm0, %xmm6

    movsd   %xmm2, %xmm0
    mulsd   .Lc11_6(%rip), %xmm0
    movsd   %xmm3, %xmm13
    mulsd   .Lcm7_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    movsd   %xmm4, %xmm13
    mulsd   .Lc2_6(%rip), %xmm13
    addsd   %xmm13, %xmm0
    mulsd   %xmm0, %xmm7

    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0
    addsd   %xmm0, %xmm5
    movsd   %xmm5, 48(%rsp)

    movsd   40(%rsp), %xmm0             # up
    movsd   48(%rsp), %xmm1             # um
    movsd   %xmm0, %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm4, %xmm3
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm3
    ja      .Lmono_done
    movsd   %xmm2, %xmm0
    movsd   %xmm2, %xmm1
.Lmono_done:

    movq    %r9, %rax
    imulq   $7, %rax, %rax
    addq    %rcx, %rax
    movsd   %xmm0, (%r14,%rax,8)
    movsd   %xmm1, (%r13,%rax,8)

    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lvar_loop

    movq    %r9, %rax
    imulq   $7, %rax, %rax

    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1

    movsd   (%r14,%rax,8), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r14,%rax,8)

    movsd   32(%r14,%rax,8), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r14,%rax,8)

    movsd   (%r13,%rax,8), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r13,%rax,8)

    movsd   32(%r13,%rax,8), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r13,%rax,8)

    incq    %r9
    cmpq    %r15, %r9
    jl      .Lcell_loop

    addq    $72, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone_noframe:
    ret

.size spark_weno, .-spark_weno

.section .rodata
.align 8
.Lone:     .double 1.0
.Lfour:    .double 4.0
.Lthree:   .double 3.0
.Lc1312:   .double 1.0833333333333333
.Lc025:    .double 0.25
.Leps:     .double 1e-36
.Lw01:     .double 0.1
.Lw06:     .double 0.6
.Lw03:     .double 0.3
.Lc2_6:    .double 0.3333333333333333
.Lcm7_6:   .double -1.1666666666666667
.Lc11_6:   .double 1.8333333333333333
.Lcm1_6:   .double -0.16666666666666666
.Lc5_6:    .double 0.8333333333333334
.Lmaskabs: .quad 0x7fffffffffffffff
           .quad 0
