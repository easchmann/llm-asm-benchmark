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

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14

    cmpq    $0, %r12
    jle     .Lret

    xorq    %r15, %r15

.Lloop:
    # Compute base address: q + 7*(i+2)*8
    # We need to access:
    # Q(i+1, PRES) = q[7*(i+1+2)+4] = q[7*i + 25]
    # Q(i-1, PRES) = q[7*(i-1+2)+4] = q[7*i + 11]
    # Q(i+2, PRES) = q[7*(i+2+2)+4] = q[7*i + 32]
    # Q(i-2, PRES) = q[7*(i-2+2)+4] = q[7*i + 4]
    # Q(i, GAMC)   = q[7*(i+0+2)+5] = q[7*i + 19]
    # Q(i, PRES)   = q[7*(i+0+2)+4] = q[7*i + 18]
    # Q(i+1, VELX) = q[7*(i+1+2)+1] = q[7*i + 22]
    # Q(i, VELX)   = q[7*(i+0+2)+1] = q[7*i + 15]
    
    # Since we can't use scale of 7, we compute the address manually
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %r15
    addq    $16, %r15  # 7*i + 16, but we need offsets from this base
    # Actually let's compute base = q + 7*i*8
    # We'll use %rax as the base offset from q
    movq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %r13, %rax

    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    # Q(i+1, PRES) is at offset 25*8 from q + 7*i*8
    # Q(i-1, PRES) is at offset 11*8 from q + 7*i*8
    movsd   25*8(%rax), %xmm6
    movsd   11*8(%rax), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, -16(%rbp)

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    # Q(i+2, PRES) is at offset 32*8 from q + 7*i*8
    # Q(i-2, PRES) is at offset 4*8 from q + 7*i*8
    movsd   32*8(%rax), %xmm7
    movsd   4*8(%rax), %xmm3
    subsd   %xmm3, %xmm7
    movsd   %xmm7, -24(%rbp)

    # dp = abs(dp)
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm6
    jae     .Ldp_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm6
.Ldp_nonneg:

    # dp2 = abs(dp2)
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm7
    jae     .Ldp2_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm7
.Ldp2_nonneg:

    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    movsd   .Lone_e_99(%rip), %xmm3
    ucomisd %xmm3, %xmm7
    jae     .Ldp2_big
    movsd   %xmm3, %xmm7
.Ldp2_big:

    divsd   %xmm7, %xmm6

    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    # Use the original dp (before abs) from the stack
    movsd   -16(%rbp), %xmm0
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jae     .Ldp0_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm0
.Ldp0_nonneg:

    movsd   19*8(%rax), %xmm7
    movsd   18*8(%rax), %xmm3
    mulsd   %xmm3, %xmm7
    divsd   %xmm7, %xmm0
    movsd   %xmm0, -32(%rbp)

    # a = (0.85 - b) / 0.10
    movsd   .Lconst_085(%rip), %xmm7
    subsd   %xmm6, %xmm7
    movsd   .Lconst_010(%rip), %xmm3
    divsd   %xmm3, %xmm7

    # a = min(a, 1.0)
    movsd   .Lconst_10(%rip), %xmm3
    ucomisd %xmm3, %xmm7
    jae     .La_le_1
    movsd   %xmm3, %xmm7
.La_le_1:

    # a = max(a, 0.0)
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm7
    jae     .La_nonneg
    movsd   %xmm3, %xmm7
.La_nonneg:

    movsd   %xmm7, -40(%rbp)

    # f = 1.0
    movsd   .Lconst_10(%rip), %xmm0

    # if Q(i+1, VELX) < Q(i, VELX)
    movsd   22*8(%rax), %xmm1
    movsd   15*8(%rax), %xmm2
    ucomisd %xmm2, %xmm1
    jae     .Lvelx_done

    # fz = (0.75 - z) / 0.50
    movsd   -32(%rbp), %xmm7
    movsd   .Lconst_075(%rip), %xmm3
    subsd   %xmm7, %xmm3
    movsd   .Lconst_050(%rip), %xmm7
    divsd   %xmm7, %xmm3

    # fz = min(fz, 1.0)
    movsd   .Lconst_10(%rip), %xmm7
    ucomisd %xmm7, %xmm3
    jae     .Lfz_le_1
    movsd   %xmm7, %xmm3
.Lfz_le_1:

    # f = max(a, fz)
    movsd   -40(%rbp), %xmm7
    ucomisd %xmm7, %xmm3
    jae     .Lfz_ge_a
    movsd   %xmm7, %xmm3
.Lfz_ge_a:

    movsd   %xmm3, %xmm0

.Lvelx_done:
    # f = min(f, 1.0)
    movsd   .Lconst_10(%rip), %xmm3
    ucomisd %xmm3, %xmm0
    jae     .Lf_le_1
    movsd   %xmm3, %xmm0
.Lf_le_1:

    # flat[i] = f
    movsd   %xmm0, 0(%r14,%r15,8)

    incq    %r15
    cmpq    %r12, %r15
    jl      .Lloop

.Lret:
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
