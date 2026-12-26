    .text
    .globl ni_flattening
    .type ni_flattening,@function

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # i = 0
    leaq    112(%rsi), %rax     # base = q + (0+2)*56  (cell record pointer for i)
    movapd  abs_mask(%rip), %xmm15   # abs mask, kept resident

.Lloop:
    # d1 = |p[i+1] - p[i-1]|
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm15, %xmm0        # xmm0 = d1

    # d2 = |p[i+2] - p[i-2]|
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm15, %xmm1        # xmm1 = d2

    # denom = max(d2, 1e-99)
    movsd   %xmm1, %xmm2
    maxsd   const_eps(%rip), %xmm2

    # b = d1 / denom
    movsd   %xmm0, %xmm3
    divsd   %xmm2, %xmm3

    # gp = gamma[i] * p[i]
    movsd   40(%rax), %xmm4
    mulsd   32(%rax), %xmm4

    # z = d1 / gp
    movsd   %xmm0, %xmm5
    divsd   %xmm4, %xmm5

    # t = (0.85 - b) / 0.10
    movsd   const_085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   const_010(%rip), %xmm6

    # a = max(0, min(1, t))
    minsd   const_one(%rip), %xmm6
    maxsd   const_zero(%rip), %xmm6   # xmm6 = a

    # check u[i+1] < u[i]
    movsd   64(%rax), %xmm7      # u[i+1]
    movsd   8(%rax), %xmm8       # u[i]
    comisd  %xmm8, %xmm7         # CF=1 if u[i+1] < u[i]
    jae     .Lnobranch

    # t2 = (0.75 - z) / 0.50
    movsd   const_075(%rip), %xmm9
    subsd   %xmm5, %xmm9
    divsd   const_050(%rip), %xmm9

    # f = max(a, min(1, t2))
    minsd   const_one(%rip), %xmm9
    maxsd   %xmm6, %xmm9
    movsd   %xmm9, %xmm6
    jmp     .Lstore

.Lnobranch:
    movsd   const_one(%rip), %xmm6   # f = 1

.Lstore:
    minsd   const_one(%rip), %xmm6   # flat[i] = min(1, f)
    movsd   %xmm6, (%rdx)

    addq    $56, %rax
    addq    $8, %rdx
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
const_eps:
    .double 1e-99
const_085:
    .double 0.85
const_010:
    .double 0.10
const_075:
    .double 0.75
const_050:
    .double 0.50
const_one:
    .double 1.0
const_zero:
    .double 0.0
