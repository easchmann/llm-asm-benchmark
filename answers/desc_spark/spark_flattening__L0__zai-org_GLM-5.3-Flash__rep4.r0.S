# spark_flattening: computes the "flattening" coefficient of the FLASH/CASTRO
# shock-detector for n cells from a primitive-state array q with 3 guard cells
# on each side, 7 doubles per cell.
#
# void spark_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat          (System V AMD64)
#
# Per output cell i:
#   m = min over ii in {i-1, i, i+1} of f(ii), where
#   dp   = Q(ii+1,PRES) - Q(ii-1,PRES)
#   dp2  = Q(ii+2,PRES) - Q(ii-2,PRES)
#   beta = |dp| / max(|dp2|, 1e-99)
#   z    = |dp| / (Q(ii,GAMC) * Q(ii,PRES))
#   f    = clamp((0.85 - beta) / 0.10, 0, 1)
#   if (Q(ii+1,VELX) < Q(ii-1,VELX)) f = max(f, min((0.75 - z) / 0.5, 1))
#   else                             f = 1
#
# Variable x of cell i lives at q + 7*(i+3) + x.
# Relative to p = &Q(ii, 0) (7 doubles per cell):
#   PRES(ii-2)=-10  PRES(ii-1)=-3  PRES(ii)=4  PRES(ii+1)=11  PRES(ii+2)=18
#   VELX(ii-1)=-6   VELX(ii+1)=8   GAMC(ii)=5

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    # Load constants into registers (xmm regs are all caller-saved, so this
    # must be done on every call).
    movsd   .Labs_mask(%rip), %xmm8     # |x| mask
    movsd   .Leps(%rip),      %xmm9     # 1e-99
    movsd   .Lc85(%rip),      %xmm10    # 0.85
    movsd   .Ld10(%rip),      %xmm11    # 0.10  (0.85 - 0.75)
    movsd   .Lone(%rip),      %xmm12    # 1.0
    movsd   .Lzero(%rip),     %xmm13    # 0.0
    movsd   .Lc75(%rip),      %xmm14    # 0.75
    movsd   .Lhalf(%rip),     %xmm15    # 0.50  (0.75 - 0.25)

    movq    %rdi, %r11                  # r11 = n  (loop counter, volatile reg ok)
    leaq    14(%rsi), %r8               # r8 = &Q(i-1, DENS) with i = 0  (q + 7*(-1+3))

.Louter:
    movaps  %xmm12, %xmm0               # m = 1.0
    movq    %r8, %r9                    # r9 = current ii pointer
    movl    $3, %r10d                   # inner loop: 3 values of ii

1:  # ---- compute f for cell at r9, result -> xmm4 -------------------------
    movsd   11(%r9), %xmm1              # Q(ii+1, PRES)
    subsd   -3(%r9), %xmm1              # dp
    movsd   18(%r9), %xmm2              # Q(ii+2, PRES)
    subsd   -10(%r9), %xmm2             # dp2
    andpd   %xmm8, %xmm1                # ad = |dp|
    andpd   %xmm8, %xmm2                # ad2 = |dp2|
    maxsd   %xmm9, %xmm2                # den = max(ad2, 1e-99)
    movaps  %xmm1, %xmm5                # keep copy of ad
    divsd   %xmm2, %xmm1                # beta = ad / den
    movsd   5(%r9), %xmm3               # Q(ii, GAMC)
    mulsd   4(%r9), %xmm3               # gamma * pressure
    divsd   %xmm3, %xmm5                # z = ad / (gamma * pressure)
    movsd   %xmm10, %xmm4               # 0.85
    subsd   %xmm1, %xmm4                # 0.85 - beta
    divsd   %xmm11, %xmm4               # (0.85 - beta) / 0.10
    minsd   %xmm12, %xmm4               # f = min(f, 1.0)
    maxsd   %xmm13, %xmm4               # f = max(f, 0.0)

    # if (Q(ii+1, VELX) < Q(ii-1, VELX))
    movsd   8(%r9), %xmm6               # Q(ii+1, VELX)
    comisd  -6(%r9), %xmm6              # compare with Q(ii-1, VELX)
    jae     2f                          # not less  -> else branch
    jp      2f                          # unordered -> else branch (NaN-safe)
    movaps  %xmm14, %xmm6               # 0.75
    subsd   %xmm5, %xmm6                # 0.75 - z
    divsd   %xmm15, %xmm6               # fz = (0.75 - z) / 0.50
    minsd   %xmm12, %xmm6               # fz = min(fz, 1.0)
    maxsd   %xmm6, %xmm4                # f = max(f, fz)
    jmp     3f
2:  movaps  %xmm12, %xmm4               # else: f = 1.0
3:
    minsd   %xmm4, %xmm0                # m = min(m, f)
    addq    $7, %r9                     # next ii
    decl    %r10d
    jnz     1b
    # -----------------------------------------------------------------------

    movsd   %xmm0, (%rdx)               # flat[i] = m
    addq    $8, %rdx
    addq    $7, %r8                     # advance base to &Q(i, DENS) for next i
    decq    %r11
    jnz     .Louter
    ret

    .p2align 3
    .section .rodata
.Labs_mask:  .quad   0x7fffffffffffffff    # |x| mask for IEEE double
.Leps:       .double 1e-99
.Lc85:       .double 0.85
.Ld10:       .double 0.1
.Lone:       .double 1.0
.Lzero:      .double 0.0
.Lc75:       .double 0.75
.Lhalf:      .double 0.5
