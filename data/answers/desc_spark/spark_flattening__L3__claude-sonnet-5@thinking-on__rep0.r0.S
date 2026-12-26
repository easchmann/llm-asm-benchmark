# spark_flattening: compute flattening coefficients
# void spark_flattening(long n, const double *q, double *flat)
#
# q layout: cell i (i from -3 to n+2) has 7 doubles starting at
# q[7*(i+3)+0..6] = density, vx, vy, vz, pressure, gamma, e
# field byte offsets within a cell: density=0, vx=8, vy=16, vz=24,
# pressure=32, gamma=40, e=48; each cell is 56 bytes.
#
# Address of cell k's first field (relative to q) = q + 56*k + 168.

.section .rodata
.align 16
L_abs_mask:
    .quad 0x7fffffffffffffff
L_eps:
    .double 1e-99
L_0_85:
    .double 0.85
L_10:
    .double 10.0
L_0_75:
    .double 0.75
L_2:
    .double 2.0
L_0:
    .double 0.0
L_1:
    .double 1.0

.text
.globl spark_flattening
.type spark_flattening,@function

# Compute the "value for j" where j = i + bias/56, result left in \target.
# %rax must hold base_i = q + 168 + 56*i (pointer to cell i's density field).
# Uses xmm0-xmm3 as scratch, xmm8-xmm15 as constants (must be preloaded).
.macro VAL target, bias
    movsd (\bias-24)(%rax), %xmm0      # p(j-1)
    movsd (\bias+88)(%rax), %xmm1      # p(j+1)
    subsd %xmm0, %xmm1                  # xmm1 = p(j+1) - p(j-1)
    andpd %xmm8, %xmm1                  # xmm1 = d = |p(j+1)-p(j-1)|

    movsd (\bias-80)(%rax), %xmm2      # p(j-2)
    movsd (\bias+144)(%rax), %xmm3     # p(j+2)
    subsd %xmm2, %xmm3                  # p(j+2) - p(j-2)
    andpd %xmm8, %xmm3                  # |p(j+2)-p(j-2)|
    maxsd %xmm9, %xmm3                  # denom = max(..., eps)

    movapd %xmm1, %xmm0                 # xmm0 = d
    divsd %xmm3, %xmm0                  # xmm0 = beta = d/denom

    movsd (\bias+32)(%rax), %xmm2      # p(j)
    movsd (\bias+40)(%rax), %xmm3      # gamma(j)
    mulsd %xmm2, %xmm3                  # xmm3 = gamma(j)*p(j)

    divsd %xmm3, %xmm1                  # xmm1 = z = d/(gamma(j)*p(j))

    movsd (\bias-48)(%rax), %xmm2      # vx(j-1)
    movsd (\bias+64)(%rax), %xmm3      # vx(j+1)
    comisd %xmm2, %xmm3                 # CF=1 iff vx(j+1) < vx(j-1)
    jae .Lelse\@

    movapd %xmm10, %xmm2                # 0.85
    subsd %xmm0, %xmm2                  # 0.85 - beta
    mulsd %xmm11, %xmm2                 # /(0.85-0.75)
    maxsd %xmm14, %xmm2                 # clamp lower 0
    minsd %xmm15, %xmm2                 # clamp upper 1

    movapd %xmm12, %xmm3                # 0.75
    subsd %xmm1, %xmm3                  # 0.75 - z
    mulsd %xmm13, %xmm3                 # /(0.75-0.25)
    minsd %xmm15, %xmm3                 # cap at 1

    movapd %xmm2, \target
    maxsd %xmm3, \target                # larger of the two
    jmp .Ldone\@
.Lelse\@:
    movapd %xmm15, \target              # value = 1
.Ldone\@:
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    movsd   L_abs_mask(%rip), %xmm8
    movsd   L_eps(%rip), %xmm9
    movsd   L_0_85(%rip), %xmm10
    movsd   L_10(%rip), %xmm11
    movsd   L_0_75(%rip), %xmm12
    movsd   L_2(%rip), %xmm13
    movsd   L_0(%rip), %xmm14
    movsd   L_1(%rip), %xmm15

    movq    %rsi, %rax
    addq    $168, %rax          # rax = base_i for i=0
    xorq    %rcx, %rcx          # i = 0

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Lret

    VAL     %xmm4, -56          # value for j = i-1
    VAL     %xmm5, 0            # value for j = i
    VAL     %xmm6, 56           # value for j = i+1

    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4
    movsd   %xmm4, (%rdx)

    addq    $56, %rax
    addq    $8, %rdx
    incq    %rcx
    jmp     .Lloop

.Lret:
    ret

.size spark_flattening, .-spark_flattening
