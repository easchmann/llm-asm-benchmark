# spark_flattening.S
#
# void spark_flattening(long n, const double *q, double *flat)
#
# Computes a shock-flattening coefficient for each of the n interior
# cells.  q holds n+6 cells (indices -3 .. n+2), 7 doubles per cell:
#   density, x-vel, y-vel, z-vel, pressure, gamma, rho*e
# Q(i,v) = q[7*(i+3)+v]  ->  with p = q_bytes + 56*ii:
#   Q(ii-2,v): p + 56*1 + 8v      Q(ii+2,v): p + 56*5 + 8v
#   Q(ii-1,v): p + 56*2 + 8v      Q(ii+1,v): p + 56*4 + 8v
#   Q(ii  ,v): p + 56*3 + 8v
#
# Only SSE2 scalar double instructions are used.  The velocity test is
# made branchless with an ordered mask (cmpltsd): unordered comparisons
# select f = 1.0, matching the C reference (NaN fails "a < b").
#
# GNU assembler, AT&T syntax, System V AMD64.  Leaf function, no calls,
# no stack frame (only caller-saved registers are modified).

    .text
    .globl  spark_flattening
    .p2align 4
spark_flattening:
    # constant registers
    movsd   .L_abs(%rip), %xmm10        # |x| mask (low lane)
    movsd   .L_one(%rip), %xmm11        # 1.0
    pxor    %xmm12, %xmm12              # 0.0

    mov     %rdi, %rcx                  # n
    mov     %rsi, %r11                  # q + 56*i (cell base, starts at q)
                                        # rdx = flat, advanced by 8 each iter
.Louter:
    movsd   .L_one(%rip), %xmm0         # m = 1.0

    lea     -56(%r11), %r8              # p for ii = i-1
    mov     $3, %r10                    # 3 iterations: ii-1 .. ii+1

.Lii:
    # dp  = Q(ii+1,PRES) - Q(ii-1,PRES)
    movsd   256(%r8), %xmm2             # p + 56*4 + 32
    subsd   144(%r8), %xmm2             # p + 56*2 + 32
    # dp2 = Q(ii+2,PRES) - Q(ii-2,PRES)
    movsd   312(%r8), %xmm3             # p + 56*5 + 32
    subsd   88(%r8), %xmm3              # p + 56*1 + 32

    andpd   %xmm10, %xmm2               # ad  = |dp|
    andpd   %xmm10, %xmm3               # ad2 = |dp2|
    maxsd   .L_tiny(%rip), %xmm3        # ad2 = max(ad2, 1e-99)

    # beta = ad / ad2 ; f = (0.85 - beta) / 0.10 clamped to [0,1]
    movsd   %xmm2, %xmm4
    divsd   %xmm3, %xmm4                # beta
    movsd   .L_c085(%rip), %xmm1
    subsd   %xmm4, %xmm1                # 0.85 - beta
    mulsd   .L_c10(%rip), %xmm1         # * 10.0  (divide by 0.85-0.75)
    minsd   .L_one(%rip), %xmm1         # clamp upper (f < 1 ? f : 1)
    maxsd   %xmm12, %xmm1               # clamp lower (f > 0 ? f : 0)

    # z = ad / (gamma * pressure)
    movsd   208(%r8), %xmm7             # Q(ii,GAMC):  p + 168 + 40
    mulsd   200(%r8), %xmm7             # Q(ii,PRES):  p + 168 + 32
    movsd   %xmm2, %xmm5
    divsd   %xmm7, %xmm5                # z

    # fz = (0.75 - z) / 0.50, clamped to 1.0 from above
    movsd   .L_c075(%rip), %xmm6
    subsd   %xmm5, %xmm6                # 0.75 - z
    mulsd   .L_c2(%rip), %xmm6          # * 2.0  (divide by 0.75-0.25)
    minsd   .L_one(%rip), %xmm6         # fz = min(fz, 1.0)

    # candidate on the rarefaction branch: max(f, fz)
    maxsd   %xmm6, %xmm1

    # branchless velocity test:
    #   if Q(ii+1,VELX) < Q(ii-1,VELX): f = max(f, fz)  (candidate)
    #   else:                            f = 1.0
    # cmpltsd is an ordered comparison: NaN yields mask = 0 -> f = 1.0,
    # which matches the C ternary.
    movsd   232(%r8), %xmm4             # Q(ii+1,VELX): p + 224 + 8
    movsd   120(%r8), %xmm8             # Q(ii-1,VELX): p + 112 + 8
    cmpltsd %xmm8, %xmm4                # xmm4 = (velx+ < velx-) ? -1 : 0
    andpd   %xmm4, %xmm1                # f  = cand & mask
    andnpd  %xmm11, %xmm4               # ~mask & 1.0
    orpd    %xmm4, %xmm1                # f |= 1.0 & ~mask

    # m = min(m, f)
    minsd   %xmm1, %xmm0

    add     $56, %r8                    # next ii
    dec     %r10
    jne     .Lii

    # store flat[i]
    movsd   %xmm0, (%rdx)
    add     $56, %r11                   # advance one cell
    add     $8, %rdx                    # next output element
    dec     %rcx
    jne     .Louter

    ret

    .section .rodata
    .p2align 4
.L_abs:     .quad   0x7fffffffffffffff   # absolute-value bit mask
.L_tiny:    .double 1e-99
.L_c085:    .double 0.85
.L_c10:     .double 10.0
.L_c075:    .double 0.75
.L_c2:      .double 2.0
.L_one:     .double 1.0
