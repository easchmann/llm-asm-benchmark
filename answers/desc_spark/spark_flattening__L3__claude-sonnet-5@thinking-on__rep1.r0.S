# spark_flattening: compute flattening coefficients for n cells
# ABI: void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat

.section .rodata
.align 16
.LC_absmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000
.align 8
.LC_eps:
    .double 1e-99
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0
.LC_c085:
    .double 0.85
.LC_c075:
    .double 0.75
.LC_c10:
    .double 10.0
.LC_c2:
    .double 2.0

.text
.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    xor %r9, %r9            # i = 0
.Louter:
    cmp %rdi, %r9
    jge .Ldone

    movsd .LC_one(%rip), %xmm0   # running min accumulator, start at 1.0
    mov %r9, %r10
    dec %r10                     # j = i - 1
    xor %rcx, %rcx                # k = 0 (0,1,2 -> j = i-1, i, i+1)
.Linner:
    # base_j = q + 56*j + 168   (start of cell j's 7-double block)
    imul $56, %r10, %rax
    add %rsi, %rax
    add $168, %rax

    movsd -80(%rax), %xmm1       # P(j-2)
    movsd -24(%rax), %xmm2       # P(j-1)
    movsd  88(%rax), %xmm3       # P(j+1)
    movsd 144(%rax), %xmm4       # P(j+2)
    movsd  32(%rax), %xmm5       # P(j)
    movsd  40(%rax), %xmm6       # gamma(j)
    movsd -48(%rax), %xmm7       # vx(j-1)
    movsd  64(%rax), %xmm8       # vx(j+1)

    # d = |P(j+1) - P(j-1)|
    movapd %xmm3, %xmm9
    subsd %xmm2, %xmm9
    andpd .LC_absmask(%rip), %xmm9

    # denom = max(|P(j+2)-P(j-2)|, 1e-99)
    movapd %xmm4, %xmm10
    subsd %xmm1, %xmm10
    andpd .LC_absmask(%rip), %xmm10
    maxsd .LC_eps(%rip), %xmm10

    # beta = d / denom
    movapd %xmm9, %xmm11
    divsd %xmm10, %xmm11

    # z = d / (gamma(j) * P(j))
    mulsd %xmm5, %xmm6
    movapd %xmm9, %xmm13
    divsd %xmm6, %xmm13

    # if vx(j+1) < vx(j-1) -> compute, else val = 1.0
    ucomisd %xmm7, %xmm8
    jb .Lcompute
    movsd .LC_one(%rip), %xmm1
    jmp .Lcombine
.Lcompute:
    # t1 = clamp((0.85 - beta) * 10.0, 0, 1)
    movsd .LC_c085(%rip), %xmm14
    subsd %xmm11, %xmm14
    mulsd .LC_c10(%rip), %xmm14
    maxsd .LC_zero(%rip), %xmm14
    minsd .LC_one(%rip), %xmm14

    # t2 = min((0.75 - z) * 2.0, 1)
    movsd .LC_c075(%rip), %xmm15
    subsd %xmm13, %xmm15
    mulsd .LC_c2(%rip), %xmm15
    minsd .LC_one(%rip), %xmm15

    # val = max(t1, t2)
    maxsd %xmm15, %xmm14
    movapd %xmm14, %xmm1
.Lcombine:
    minsd %xmm1, %xmm0

    inc %r10
    inc %rcx
    cmp $3, %rcx
    jl .Linner

    movsd %xmm0, (%rdx, %r9, 8)
    inc %r9
    jmp .Louter

.Ldone:
    ret
.size spark_flattening, .-spark_flattening
