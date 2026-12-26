# spark_flattening.S
#
# void spark_flattening(long n, const double *q, double *flat)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Scalar SSE2 implementation (SSE2 is baseline on x86-64).
#
# q layout: 7 doubles per cell, cell index c maps to q[7*(c+3)+v]:
#   v=0 density, v=1 x-velocity, v=2..3 y/z-velocity, v=4 pressure,
#   v=5 gamma, v=6 internal energy per unit volume.
# Byte offset of element v of cell c: 56*c + 168 + 8*v.
#
# For each output cell i, for j = i-1, i, i+1:
#   dp   = |p_{j+1} - p_{j-1}|
#   b    = dp / max(1e-99, |p_{j+2} - p_{j-2}|)
#   a    = max(0, min(1, (0.85 - b) / 0.10))
#   Z    = dp / (gamma_j * p_j)
#   t    = min(1, (0.75 - Z) / 0.50)
#   f_j  = max(a, t)  if u_{j+1} < u_{j-1}, else 1
# flat_i = min(f_{i-1}, f_i, f_{i+1})
#
# Since every computed f_j <= 1, "f_j = 1" cases can simply be skipped
# when accumulating the running minimum (the running minimum starts at 1).
#
# NOTE: dp must be kept in a separate register: it is used both for b
# (dp / denom) and for Z (dp / (gamma_j * p_j)).

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

spark_flattening:
    # %rdi = n, %rsi = q, %rdx = flat
    push %rbx

    mov  %rsi, %r10                # %r10 = q + 56*i (byte base of cell i)
    xor  %r8,  %r8                 # i = 0

.Louter:
    lea  -56(%r10), %rbx           # %rbx = q + 56*j, j starts at i-1
    xor  %r9,  %r9                 # k = 0
    movsd .Lone(%rip), %xmm6       # running minimum, initialized to 1.0

.Linner:
    # dp = |p_{j+1} - p_{j-1}|    (pressures: v=4 -> byte 56j+200)
    movsd 256(%rbx), %xmm0         # p_{j+1}
    subsd 144(%rbx), %xmm0         # - p_{j-1}
    andpd .Labsp(%rip), %xmm0      # dp = |p_{j+1} - p_{j-1}|
    movapd %xmm0, %xmm7            # save dp (needed again for Z)

    # denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd 312(%rbx), %xmm1         # p_{j+2}
    subsd 88(%rbx),  %xmm1         # - p_{j-2}
    andpd .Labsp(%rip), %xmm1
    maxsd .Leta(%rip), %xmm1       # max(1e-99, |p_{j+2}-p_{j-2}|)

    divsd %xmm1, %xmm0             # %xmm0 = b

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .Lc085(%rip), %xmm2
    subsd %xmm0, %xmm2             # 0.85 - b
    mulsd .Lten(%rip), %xmm2       # / 0.10
    minsd .Lone(%rip), %xmm2
    maxsd .Lzero(%rip), %xmm2      # a in [0, 1]

    # Z = dp / (gamma_j * p_j)    (gamma v=5 -> byte 56j+208)
    movsd 208(%rbx), %xmm3         # gamma_j
    mulsd 200(%rbx), %xmm3         # gamma_j * p_j
    movapd %xmm7, %xmm4            # dp
    divsd %xmm3, %xmm4             # %xmm4 = Z

    # t = min(1, (0.75 - Z) / 0.50)
    movsd .Lc075(%rip), %xmm5
    subsd %xmm4, %xmm5             # 0.75 - Z
    mulsd .Ltwo(%rip), %xmm5       # / 0.50
    minsd .Lone(%rip), %xmm5       # clamp high; low side handled below

    # f candidate = max(a, t)
    maxsd %xmm2, %xmm5

    # apply only if u_{j+1} < u_{j-1}   (u: v=1 -> byte 56j+176)
    movsd 232(%rbx), %xmm0         # u_{j+1}
    comisd 120(%rbx), %xmm0        # compare with u_{j-1}
    jae  .Lskip                    # u_{j+1} >= u_{j-1}: f_j = 1, skip
    minsd %xmm5, %xmm6             # accumulate min over j
.Lskip:
    add  $56, %rbx                 # next j
    inc  %r9
    cmp  $3, %r9
    jb   .Linner

    movsd %xmm6, (%rdx)            # flat[i] = running minimum
    add  $8, %rdx
    add  $56, %r10
    inc  %r8
    cmp  %rdi, %r8
    jb   .Louter

    pop  %rbx
    ret

    .size spark_flattening, . - spark_flattening

    .section .rodata
    .align 16
.Lone:   .double 1.0
.Lzero:  .double 0.0
.Leta:   .double 1e-99
.Lc085:  .double 0.85
.Lc075:  .double 0.75
.Lten:   .double 10.0                    # 1 / (0.85 - 0.75)
.Ltwo:   .double 2.0                     # 1 / (0.75 - 0.25)
    .align 16
.Labsp:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff   # |x| mask for andpd
