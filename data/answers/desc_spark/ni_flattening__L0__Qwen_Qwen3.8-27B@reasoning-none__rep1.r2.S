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

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # q
    movq    %rdx, %r14      # flat

    cmpq    $0, %r12
    jle     .Lret

    xorq    %r15, %r15      # i = 0
    # We'll use %rbx as a base pointer that gets incremented by 56 bytes (7*8) each iteration
    # Actually, let's pre-compute the starting base: q + 16 (for i=0, we need offsets from q)
    # Let's use a different approach: maintain a pointer to the start of cell i's data in q
    # But since we need cells i-2 to i+2, let's just compute offsets each time
    # Let's use %rax as the base address = q + 56*i (i.e., q[7*i])

.Lloop:
    # base = q + 56 * i
    movq    %r15, %rax
    shlq    $3, %rax        # rax = i * 8
    addq    %rax, %rax      # rax = i * 16
    addq    %rax, %rax      # rax = i * 32
    addq    %rax, %rax      # rax = i * 64
    subq    %rax, %rax      # rax = 0? No, that's wrong.
    
    # Let me redo: we want q + 7*i*8 = q + 56*i
    # 56*i = (64 - 8)*i = 64*i - 8*i
    # Or: 56 = 32 + 16 + 8
    # So 56*i = (32*i) + (16*i) + (8*i)
    
    movq    %r15, %rax
    leaq    (,%rax,8), %rax   # rax = 8*i
    leaq    (,%rax,2), %rax   # rax = 16*i
    leaq    (,%rax,2), %rax   # rax = 32*i
    movq    %r15, %rcx
    leaq    (,%rcx,8), %rcx   # rcx = 8*i
    addq    %rcx, %rax         # rax = 40*i? No...
    
    # Simpler: just use imul
    movq    %r15, %rax
    imulq   $56, %rax
    addq    %r13, %rax         # rax = base address = q + 56*i

    # Offsets from base:
    # Q(i-2, PRES) = q[7*(i-2+2)+4] = q[7*i+4]  -> offset 4*8 = 32
    # Q(i-1, PRES) = q[7*(i-1+2)+4] = q[7*i+11] -> offset 11*8 = 88
    # Q(i, PRES)   = q[7*(i+2)+4]   = q[7*i+18] -> offset 18*8 = 144
    # Q(i, GAMC)   = q[7*(i+2)+5]   = q[7*i+19] -> offset 19*8 = 152
    # Q(i+1, PRES) = q[7*(i+1+2)+4] = q[7*i+25] -> offset 25*8 = 200
    # Q(i+2, PRES) = q[7*(i+2+2)+4] = q[7*i+32] -> offset 32*8 = 256
    # Q(i, VELX)   = q[7*(i+2)+1]   = q[7*i+15] -> offset 15*8 = 120
    # Q(i+1, VELX) = q[7*(i+1+2)+1] = q[7*i+22] -> offset 22*8 = 176

    # dp = Q(i+1, PRES) - Q(i-1, PRES)
    movsd   200(%rax), %xmm6
    movsd   88(%rax), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, -16(%rbp)   # save original dp

    # dp2 = Q(i+2, PRES) - Q(i-2, PRES)
    movsd   256(%rax), %xmm7
    movsd   32(%rax), %xmm3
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

    divsd   %xmm7, %xmm6      # xmm6 = b

    # z = dp / (Q(i, GAMC) * Q(i, PRES))
    # Use original dp from stack, take abs
    movsd   -16(%rbp), %xmm0
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jae     .Ldp0_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm0
.Ldp0_nonneg:

    movsd   152(%rax), %xmm7  # GAMC
    movsd   144(%rax), %xmm3  # PRES
    mulsd   %xmm3, %xmm7      # GAMC * PRES
    divsd   %xmm7, %xmm0      # z = dp / (GAMC * PRES)
    movsd   %xmm0, -32(%rbp)  # save z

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

    movsd   %xmm7, -40(%rbp)  # save a

    # f = 1.0
    movsd   .Lconst_10(%rip), %xmm0

    # if Q(i+1, VELX) < Q(i, VELX)
    movsd   176(%rax), %xmm1  # Q(i+1, VELX)
    movsd   120(%rax), %xmm2  # Q(i, VELX)
    ucomisd %xmm2, %xmm1
    jae     .Lvelx_done

    # fz = (0.75 - z) / 0.50
    movsd   -32(%rbp), %xmm7  # z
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
    movsd   -40(%rbp), %xmm7  # a
    ucomisd %xmm7, %xmm3
    jae     .Lfz_ge_a
    movsd   %xmm7, %xmm3
.Lfz_ge_a:

    movsd   %xmm3, %xmm0      # f = fz (which is max(a, fz))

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
