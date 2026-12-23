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

    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    # Q(i+1, PRES) = q[7*(i+1+2)+4] = q[7*(i+3)+4] = q[7i+25], byte offset = 8*(7i+25) = 56i+200
    # Q(i-1, PRES) = q[7*(i-1+2)+4] = q[7*(i+1)+4] = q[7i+11], byte offset = 8*(7i+11) = 56i+88
    movsd   200(%rax), %xmm6
    movsd   88(%rax), %xmm7
    subsd   %xmm7, %xmm6      # xmm6 = dp

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    # Q(i+2, PRES) = q[7*(i+4)+4] = q[7i+32], byte offset = 8*(7i+32) = 56i+256
    # Q(i-2, PRES) = q[7*(i+0)+4] = q[7i+4], byte offset = 8*(7i+4) = 56i+32
    movsd   256(%rax), %xmm0
    movsd   32(%rax), %xmm1
    subsd   %xmm1, %xmm0       # xmm0 = dp2

    # dp = abs(dp)
    movsd   %xmm6, %xmm7
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm7
    jae     .Ldp_nonneg
    # dp = -dp
    movsd   .Lneg_one(%rip), %xmm1
    mulsd   %xmm1, %xmm7
.Ldp_nonneg:
    movsd   %xmm7, %xmm6   # xmm6 = abs(dp)

    # dp2 = abs(dp2)
    movsd   %xmm0, %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae     .Ldp2_nonneg
    movsd   .Lneg_one(%rip), %xmm2
    mulsd   %xmm2, %xmm1
.Ldp2_nonneg:
    movsd   %xmm1, %xmm0   # xmm0 = abs(dp2)

    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    # First check if dp2 > 1e-99
    movsd   .Lone_e_99(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Ldp2_big
    # dp2 <= 1e-99, use 1e-99
    movsd   %xmm1, %xmm0
.Ldp2_big:
    # b = dp / dp2
    movsd   %xmm6, %xmm1   # dp
    divsd   %xmm0, %xmm1   # xmm1 = b

    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    # Q(i, GAMC) = q[7*(i+2)+5] = q[7i+19], byte offset = 8*(7i+19) = 56i+152
    # Q(i, PRES) = q[7*(i+2)+4] = q[7i+18], byte offset = 8*(7i+18) = 56i+144
    movsd   152(%rax), %xmm2  # GAMC
    movsd   144(%rax), %xmm3  # PRES
    mulsd   %xmm3, %xmm2      # GAMC * PRES
    movsd   %xmm6, %xmm3      # abs(dp)
    divsd   %xmm2, %xmm3      # z

    # a = (0.85 - b) / 0.10
    movsd   .Lconst_085(%rip), %xmm2
    subsd   %xmm1, %xmm2      # 0.85 - b
    movsd   .Lconst_010(%rip), %xmm4
    divsd   %xmm4, %xmm2      # a

    # a = min(a, 1.0)
    movsd   .Lconst_10(%rip), %xmm4
    ucomisd %xmm4, %xmm2
    jae     .La_le_1
    movsd   %xmm4, %xmm2
.La_le_1:

    # a = max(a, 0.0)
    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm2
    jae     .La_nonneg
    movsd   %xmm4, %xmm2
.La_nonneg:
    movsd   %xmm2, -32(%rsp)  # save a

    # f = 1.0
    movsd   .Lconst_10(%rip), %xmm0

    # if Q(i+1, VELX) < Q(i, VELX)
    # Q(i+1, VELX) = q[7*(i+3)+1] = q[7i+22], byte offset = 8*(7i+22) = 56i+176
    # Q(i, VELX) = q[7*(i+2)+1] = q[7i+15], byte offset = 8*(7i+15) = 56i+120
    movsd   176(%rax), %xmm1  # Q(i+1, VELX)
    movsd   120(%rax), %xmm4  # Q(i, VELX)
    ucomisd %xmm4, %xmm1
    jae     .Lvelx_done

    # fz = (0.75 - z) / 0.50
    movsd   %xmm3, %xmm1      # z
    movsd   .Lconst_075(%rip), %xmm4
    subsd   %xmm1, %xmm4      # 0.75 - z
    movsd   .Lconst_050(%rip), %xmm1
    divsd   %xmm1, %xmm4      # fz

    # fz = min(fz, 1.0)
    movsd   .Lconst_10(%rip), %xmm1
    ucomisd %xmm1, %xmm4
    jae     .Lfz_le_1
    movsd   %xmm1, %xmm4
.Lfz_le_1:

    # f = max(a, fz)
    movsd   -32(%rsp), %xmm1  # a
    ucomisd %xmm1, %xmm4
    jae     .Lfz_ge_a
    movsd   %xmm1, %xmm4
.Lfz_ge_a:

    # f = fz
    movsd   %xmm4, %xmm0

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

    .size ni_flattening, .-ni_flattening
