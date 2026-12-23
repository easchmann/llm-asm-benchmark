# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# cell i data located at q[7*(i+2) + v]
#
.globl ni_flattening
.type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx              # i = 0

    movsd   .Lc_1e_99(%rip), %xmm8
    movsd   .Lc_0_85(%rip), %xmm9
    movsd   .Lc_0_10(%rip), %xmm10
    movsd   .Lc_0_75(%rip), %xmm11
    movsd   .Lc_0_50(%rip), %xmm12
    movsd   .Lc_1_0(%rip), %xmm13
    movsd   .Lc_0_0(%rip), %xmm14

.Lloop:
    # base index for cell i is (i+2), each cell 7 doubles -> offset = (i+2)*7*8 bytes = (i+2)*56
    leaq    2(%rcx), %rax
    imulq   $56, %rax, %rax
    addq    %rsi, %rax              # rax = &q[7*(i+2)]  (pointer to cell i base)

    # cell i-2 base: rax - 2*56
    movq    %rax, %r8
    subq    $112, %r8
    # cell i-1 base: rax - 56
    movq    %rax, %r9
    subq    $56, %r9
    # cell i+1 base: rax + 56
    movq    %rax, %r10
    addq    $56, %r10
    # cell i+2 base: rax + 112
    movq    %rax, %r11
    addq    $112, %r11

    # pressure offset = 4*8=32, x-velocity offset=1*8=8, gamma offset=5*8=40
    movsd   32(%r10), %xmm0         # p(i+1)
    movsd   32(%r9), %xmm1          # p(i-1)
    subsd   %xmm1, %xmm0            # p(i+1)-p(i-1)
    andpd   .Lc_absmask(%rip), %xmm0 # d = |p(i+1)-p(i-1)|

    movsd   32(%r11), %xmm2         # p(i+2)
    movsd   32(%r8), %xmm3          # p(i-2)
    subsd   %xmm3, %xmm2
    andpd   .Lc_absmask(%rip), %xmm2 # |p(i+2)-p(i-2)|

    maxsd   %xmm8, %xmm2            # max(denom, 1e-99)

    movapd  %xmm0, %xmm4            # d
    divsd   %xmm2, %xmm4            # b = d / denom

    movsd   32(%rax), %xmm5         # p(i)
    movsd   40(%rax), %xmm6         # gamma(i)
    mulsd   %xmm6, %xmm5            # gamma*p(i)
    movapd  %xmm0, %xmm7            # d
    divsd   %xmm5, %xmm7            # z = d / (gamma*p(i))

    # vx(i+1) < vx(i) ?
    movsd   8(%r10), %xmm0           # vx(i+1)
    movsd   8(%rax), %xmm1           # vx(i)
    comisd  %xmm1, %xmm0             # compare vx(i+1), vx(i)
    jae     .Lelse_one                # if vx(i+1) >= vx(i) -> flat=1

    # term1 = clamp((0.85 - b)/0.10, 0, 1)
    movapd  %xmm9, %xmm2             # 0.85
    subsd   %xmm4, %xmm2             # 0.85 - b
    divsd   %xmm10, %xmm2            # /0.10
    maxsd   %xmm14, %xmm2            # max with 0
    minsd   %xmm13, %xmm2            # min with 1

    # term2 = min((0.75 - z)/0.50, 1)
    movapd  %xmm11, %xmm3            # 0.75
    subsd   %xmm7, %xmm3             # 0.75 - z
    divsd   %xmm12, %xmm3            # /0.50
    minsd   %xmm13, %xmm3            # min with 1

    maxsd   %xmm3, %xmm2             # larger of term1, term2
    minsd   %xmm13, %xmm2            # cap at 1

    movsd   %xmm2, (%rdx,%rcx,8)
    jmp     .Lnext

.Lelse_one:
    movsd   %xmm13, (%rdx,%rcx,8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 16
.Lc_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lc_1e_99:
    .double 1e-99
.Lc_0_85:
    .double 0.85
.Lc_0_10:
    .double 0.10
.Lc_0_75:
    .double 0.75
.Lc_0_50:
    .double 0.50
.Lc_1_0:
    .double 1.0
.Lc_0_0:
    .double 0.0
