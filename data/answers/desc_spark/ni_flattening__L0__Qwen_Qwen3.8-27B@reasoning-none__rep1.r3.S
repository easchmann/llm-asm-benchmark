    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Make room for temporaries (use 64 bytes for alignment safety)
    subq    $64, %rsp

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # q
    movq    %rdx, %r14      # flat

    # Check if n <= 0
    cmpq    $0, %r12
    jle     .Lret

    xorq    %r15, %r15      # i = 0

.Lloop:
    # Compute base = q + 56 * i  (56 bytes per cell)
    movq    %r15, %rax
    imulq   $56, %rax
    addq    %r13, %rax         # rax = q + 56*i

    # Offsets (relative to rax):
    # Q(i-2, PRES) = q[7*i + 4]     -> offset 4*8   = 32
    # Q(i-1, PRES) = q[7*i + 11]    -> offset 11*8  = 88
    # Q(i, VELX)   = q[7*i + 15]    -> offset 15*8  = 120
    # Q(i, PRES)   = q[7*i + 18]    -> offset 18*8  = 144
    # Q(i, GAMC)   = q[7*i + 19]    -> offset 19*8  = 152
    # Q(i+1, VELX) = q[7*i + 22]    -> offset 22*8  = 176
    # Q(i+1, PRES) = q[7*i + 25]    -> offset 25*8  = 200
    # Q(i+2, PRES) = q[7*i + 32]    -> offset 32*8  = 256

    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    movsd   200(%rax), %xmm6
    movsd   88(%rax), %xmm7
    subsd   %xmm7, %xmm6
    # Save original dp for z computation
    movsd   %xmm6, -8(%rsp)

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd   256(%rax), %xmm7
    movsd   32(%rax), %xmm3
    subsd   %xmm3, %xmm7
    # Save dp2
    movsd   %xmm7, -16(%rsp)

    # dp = abs(dp)
    movsd   %xmm6, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Ldp_nonneg
    # dp = -dp
    movsd   .Lneg_one(%rip), %xmm1
    mulsd   %xmm1, %xmm0
.Ldp_nonneg:
    movsd   %xmm0, %xmm6   # xmm6 = abs(dp)

    # dp2 = abs(dp2)
    movsd   %xmm7, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Ldp2_nonneg
    movsd   .Lneg_one(%rip), %xmm1
    mulsd   %xmm1, %xmm0
.Ldp2_nonneg:
    movsd   %xmm0, %xmm7   # xmm7 = abs(dp2)

    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    # First check if dp2 > 1e-99
    movsd   .Lone_e_99(%rip), %xmm0
    ucomisd %xmm0, %xmm7
    jae     .Ldp2_big
    # dp2 <= 1e-99, use 1e-99
    movsd   %xmm0, %xmm7
.Ldp2_big:
    # b = dp / dp2
    divsd   %xmm7, %xmm6   # xmm6 = b

    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    # Use abs(dp) from xmm6? No, we need original dp for z.
    # Wait, the C code uses dp (absolute) for both b and z.
    # Let me re-read: dp is made absolute before computing b and z.
    # So z uses abs(dp) as well.
    movsd   %xmm6, %xmm0   # abs(dp)
    movsd   152(%rax), %xmm1  # GAMC
    movsd   144(%rax), %xmm3  # PRES
    mulsd   %xmm3, %xmm1      # GAMC * PRES
    divsd   %xmm1, %xmm0      # z
    movsd   %xmm0, -24(%rsp)  # save z

    # a = (0.85 - b) / 0.10
    movsd   .Lconst_085(%rip), %xmm1
    subsd   %xmm6, %xmm1      # 0.85 - b
    movsd   .Lconst_010(%rip), %xmm3
    divsd   %xmm3, %xmm1      # a

    # a = min(a, 1.0)
    movsd   .Lconst_10(%rip), %xmm3
    ucomisd %xmm3, %xmm1
    jae     .La_le_1
    movsd   %xmm3, %xmm1
.La_le_1:

    # a = max(a, 0.0)
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    jae     .La_nonneg
    movsd   %xmm3, %xmm1
.La_nonneg:
    movsd   %xmm1, -32(%rsp)  # save a

    # f = 1.0
    movsd   .Lconst_10(%rip), %xmm0

    # if Q(i+1, VELX) < Q(i, VELX)
    movsd   176(%rax), %xmm1  # Q(i+1, VELX)
    movsd   120(%rax), %xmm3  # Q(i, VELX)
    ucomisd %xmm3, %xmm1
    jae     .Lvelx_done

    # fz = (0.75 - z) / 0.50
    movsd   -24(%rsp), %xmm1  # z
    movsd   .Lconst_075(%rip), %xmm3
    subsd   %xmm1, %xmm3      # 0.75 - z
    movsd   .Lconst_050(%rip), %xmm1
    divsd   %xmm1, %xmm3      # fz

    # fz = min(fz, 1.0)
    movsd   .Lconst_10(%rip), %xmm1
    ucomisd %xmm1, %xmm3
    jae     .Lfz_le_1
    movsd   %xmm1, %xmm3
.Lfz_le_1:

    # f = max(a, fz)
    movsd   -32(%rsp), %xmm1  # a
    ucomisd %xmm1, %xmm3
    jae     .Lfz_ge_a
    movsd   %xmm1, %xmm3
.Lfz_ge_a:

    # f = fz
    movsd   %xmm3, %xmm0

.Lvelx_done:
    # f = min(f, 1.0)
    movsd   .Lconst_10(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lf_le_1
    movsd   %xmm1, %xmm0
.Lf_le_1:

    # flat[i] = f
    movsd   %xmm0, 0(%r14,%r15,8)

    incq    %r15
    cmpq    %r12, %r15
    jl      .Lloop

.Lret:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lone_e_99:
    .double 1e-99
.Lconst_085:
    .double 0.85
.Lconst_010:
    .double 0.10
.Lconst_10:
    .double 1.0
.Lconst_075:
    .double 0.75
.Lconst_050:
    .double 0.50
.Lneg_one:
    .double -1.0
