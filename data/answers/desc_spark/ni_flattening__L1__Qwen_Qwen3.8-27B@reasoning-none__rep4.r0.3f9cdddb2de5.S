    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    .cfi_startproc
    pushq   %rbp
    .cfi_adjust_cfa_offset 8
    .cfi_rel_offset %rbp, -8
    movq    %rsp, %rbp
    .cfi_def_cfa_offset 16
    subq    $112, %rsp
    .cfi_adjust_cfa_offset 112

    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat

    testq   %rdi, %rdi
    jle     .Lend

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = q
    movq    %rdx, %r14          # r14 = flat

    # Constants in xmm (we'll reload as needed)
    # Use memory for constants to keep xmm free

    # i = 0
    movq    $0, %rcx            # rcx = i

.Lloop:
    # i in rcx
    # q in r13, flat in r14

    # Offsets for cell i: base = q + 56*(i+2)
    leaq    2(%rcx), %r8        # i+2
    leaq    (%r13,%r8,56), %r9  # r9 = &q[7*(i+2)]

    # Load values:
    # p[j] is at offset 32 from cell j start
    # u[j] is at offset 8
    # gamma[j] is at offset 40

    # p[i-2]: cell (i-2) start = q + 56*i, p at +32
    movsd   32(%r13,%rcx,56), %xmm0      # p_m2 = p[i-2]
    movapd  %xmm0, -96(%rbp)             # store p_m2

    # p[i-1]: cell (i-1) start = q + 56*(i-1), p at +32 => offset from r9: -56+32 = -24
    movsd   -24(%r9), %xmm1
    movapd  %xmm1, -88(%rbp)             # store p_m1

    # p[i]: offset 32 from r9
    movsd   32(%r9), %xmm2
    movapd  %xmm2, -80(%rbp)             # store p_0

    # p[i+1]: offset 56+32=88 from r9
    movsd   88(%r9), %xmm3
    movapd  %xmm3, -72(%rbp)             # store p_p1

    # p[i+2]: offset 112+32=144 from r9
    movsd   144(%r9), %xmm4
    movapd  %xmm4, -64(%rbp)             # store p_p2

    # u[i]: offset 8 from r9
    movsd   8(%r9), %xmm5
    movapd  %xmm5, -56(%rbp)             # store u_0

    # u[i+1]: offset 56+8=64 from r9
    movsd   64(%r9), %xmm6
    movapd  %xmm6, -48(%rbp)             # store u_p1

    # gamma[i]: offset 40 from r9
    movsd   40(%r9), %xmm7
    movapd  %xmm7, -40(%rbp)             # store gamma

    # d1 = |p[i+1] - p[i-1]|
    movapd  -72(%rbp), %xmm0             # p_p1
    movapd  -88(%rbp), %xmm1             # p_m1
    subsd   %xmm1, %xmm0                 # xmm0 = p_p1 - p_m1
    # fabs
    movapd  %xmm0, -32(%rbp)
    movsd   -32(%rbp), %xmm0
    # Check sign
    movsd   $0.0, %xmm1
    cmpsd   %xmm1, %xmm0
    jns     .Ld1_ok
    negsd   %xmm0, %xmm0
.Ld1_ok:
    movapd  %xmm0, -24(%rbp)             # d1

    # d2 = |p[i+2] - p[i-2]|
    movapd  -64(%rbp), %xmm0             # p_p2
    movapd  -96(%rbp), %xmm1             # p_m2
    subsd   %xmm1, %xmm0                 # xmm0 = p_p2 - p_m2
    movapd  %xmm0, -32(%rbp)
    movsd   -32(%rbp), %xmm0
    movsd   $0.0, %xmm1
    cmpsd   %xmm1, %xmm0
    jns     .Ld2_ok
    negsd   %xmm0, %xmm0
.Ld2_ok:
    movapd  %xmm0, -16(%rbp)             # d2

    # b = d1 / max(d2, 1e-99)
    movapd  -16(%rbp), %xmm0             # d2
    movsd   $1e-99, %xmm1
    maxsd   %xmm1, %xmm0                 # xmm0 = max(d2, 1e-99)
    movapd  -24(%rbp), %xmm1             # d1
    divsd   %xmm0, %xmm1                 # xmm1 = d1 / max(d2, 1e-99) = b
    movapd  %xmm1, -8(%rbp)              # b

    # z = d1 / (gamma[i] * p[i])
    movapd  -40(%rbp), %xmm0             # gamma
    movapd  -80(%rbp), %xmm1             # p_0
    mulsd   %xmm1, %xmm0                 # xmm0 = gamma * p
    movapd  -24(%rbp), %xmm1             # d1
    divsd   %xmm0, %xmm1                 # xmm1 = d1 / (gamma * p) = z
    movapd  %xmm1, 0(%rbp)               # z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    # (0.85 - b)
    movsd   $0.85, %xmm0
    movapd  -8(%rbp), %xmm1              # b
    subsd   %xmm1, %xmm0                 # xmm0 = 0.85 - b
    # divide by 0.10
    movsd   $0.10, %xmm1
    divsd   %xmm1, %xmm0                 # xmm0 = (0.85 - b) / 0.10
    # min(1, xmm0)
    movsd   $1.0, %xmm1
    minsd   %xmm0, %xmm1                 # xmm1 = min(1, (0.85-b)/0.10)
    # max(0, xmm1)
    movsd   $0.0, %xmm0
    maxsd   %xmm1, %xmm0                 # xmm0 = max(0, min(1, (0.85-b)/0.10)) = a
    movapd  %xmm0, 8(%rbp)               # a

    # f = 1
    movsd   $1.0, %xmm0                  # f = 1

    # if u[i+1] < u[i]:
    movapd  -48(%rbp), %xmm1             # u_p1
    movapd  -56(%rbp), %xmm2             # u_0
    comisd  %xmm2, %xmm1                 # compare u_p1 with u_0
    jnl     .Lno_cond                     # if u_p1 >= u_0, skip

    # f = max(a, min(1, (0.75 - z) / 0.50))
    # (0.75 - z)
    movsd   $0.75, %xmm1
    movapd  0(%rbp), %xmm2               # z
    subsd   %xmm2, %xmm1                 # xmm1 = 0.75 - z
    # divide by 0.50
    movsd   $0.50, %xmm2
    divsd   %xmm2, %xmm1                 # xmm1 = (0.75-z)/0.50
    # min(1, xmm1)
    movsd   $1.0, %xmm2
    minsd   %xmm1, %xmm2                 # xmm2 = min(1, (0.75-z)/0.50)
    # max(a, xmm2)
    movapd  8(%rbp), %xmm0               # a
    maxsd   %xmm2, %xmm0                 # xmm0 = max(a, min(1, (0.75-z)/0.50))
    # f = xmm0
.Lno_cond:
    # flat[i] = min(1, f)
    movsd   $1.0, %xmm1
    minsd   %xmm0, %xmm1                 # xmm1 = min(1, f)
    movsd   %xmm1, 0(%r14,%rcx,8)        # flat[i] = min(1, f)

    # i++
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lloop

.Lend:
    addq    $112, %rsp
    movq    %rbp, %rsp
    popq    %rbp
    ret
    .cfi_endproc

    .size ni_flattening, .-ni_flattening
