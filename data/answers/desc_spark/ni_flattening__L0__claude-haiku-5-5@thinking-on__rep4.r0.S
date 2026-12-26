# ni_flattening: x86-64 SysV, GNU as (AT&T syntax), SSE2 scalar code.
#
# Arguments: %rdi = n, %rsi = q, %rdx = flat
#
# Cell i starts at byte offset 56*(i+2) from q. The loop keeps a pointer
# %r9 to the start of cell i and reaches the neighbours with fixed
# displacements (cell i+k is at 56*k from %r9).
#
# MIN/MAX operand order follows the C ternaries exactly:
#   minsd dst,src -> dst < src ? dst : src
#   maxsd dst,src -> dst > src ? dst : src
# so NaN handling matches the reference expressions.

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     9f

    xorpd   %xmm15, %xmm15              # 0.0
    movsd   .LCsign(%rip), %xmm14       # sign-bit mask
    movsd   .LCtiny(%rip), %xmm13       # 1e-99

    xorl    %ecx, %ecx                  # i = 0
    leaq    112(%rsi), %r9              # p = &cell(0)

    .p2align 4
1:
    # dp = |P(i+1) - P(i-1)|
    movsd   88(%r9), %xmm0              # PRES(i+1)
    subsd   -24(%r9), %xmm0             # - PRES(i-1)
    movapd  %xmm0, %xmm1
    cmpltsd %xmm15, %xmm1               # mask = (dp < 0)
    andpd   %xmm14, %xmm1               # sign bit if negative
    xorpd   %xmm1, %xmm0                # dp = dp < 0 ? -dp : dp

    # dp2 = |P(i+2) - P(i-2)|
    movsd   144(%r9), %xmm2             # PRES(i+2)
    subsd   -80(%r9), %xmm2             # - PRES(i-2)
    movapd  %xmm2, %xmm3
    cmpltsd %xmm15, %xmm3
    andpd   %xmm14, %xmm3
    xorpd   %xmm3, %xmm2                # dp2

    # den = dp2 > 1e-99 ? dp2 : 1e-99 ; b = dp / den
    maxsd   %xmm13, %xmm2
    movapd  %xmm0, %xmm4
    divsd   %xmm2, %xmm4                # xmm4 = b

    # z = dp / (GAMC(i) * PRES(i))
    movsd   40(%r9), %xmm5              # GAMC(i)
    mulsd   32(%r9), %xmm5              # * PRES(i)
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6                # xmm6 = z

    # a = (0.85 - b) / 0.10 ; clamp to [0, 1]
    movsd   .LC085(%rip), %xmm7
    subsd   %xmm4, %xmm7
    divsd   .LC010(%rip), %xmm7
    minsd   .LC1(%rip), %xmm7           # a = a < 1 ? a : 1
    maxsd   %xmm15, %xmm7               # a = a > 0 ? a : 0

    # f = 1.0 ; if VELX(i+1) < VELX(i) { fz = ...; f = max(a, fz) }
    movsd   .LC1(%rip), %xmm8           # f = 1.0
    movsd   64(%r9), %xmm9              # VELX(i+1)
    movsd   8(%r9), %xmm10              # VELX(i)
    ucomisd %xmm9, %xmm10               # ja: VELX(i) > VELX(i+1), ordered
    jbe     2f

    movsd   .LC075(%rip), %xmm11
    subsd   %xmm6, %xmm11               # 0.75 - z
    divsd   .LC050(%rip), %xmm11        # / 0.50
    minsd   .LC1(%rip), %xmm11          # fz = fz < 1 ? fz : 1

    movapd  %xmm7, %xmm8
    maxsd   %xmm11, %xmm8               # f = a > fz ? a : fz

2:
    minsd   .LC1(%rip), %xmm8           # f = f < 1 ? f : 1
    movsd   %xmm8, (%rdx,%rcx,8)        # flat[i] = f

    addq    $56, %r9                    # next cell
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      1b

9:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.LCsign:
    .quad 0x8000000000000000
.LCtiny:
    .double 1e-99
.LC1:
    .double 1.0
.LC085:
    .double 0.85
.LC010:
    .double 0.10
.LC075:
    .double 0.75
.LC050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
