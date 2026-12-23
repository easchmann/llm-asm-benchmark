# spark_shockdetect -- GNU as, AT&T syntax, x86-64 Linux, System V ABI
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
#   %rdi = n, %rsi = q, %xmm0 = tiny, %rdx = shock
#
# For every cell i in [0, n):
#   minp  = min over ii in {i-1, i, i+1} of Q(ii, PRES)
#   minc  = min over ii of sqrt(Q(ii, GAMC) * Q(ii, PRES) / max(Q(ii, DENS), tiny))
#   divv  = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
#   gradp = |0.5 * (Q(i+1, PRES) - Q(i-1, PRES))|
#   shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
#
# Addressing: with %r8 = q + 56*i, byte offsets are:
#   cell i-1 : DENS +0,  PRES +32,  GAMC +40
#   cell i   : DENS +56, VELX +64, PRES +88,  GAMC +96
#   cell i+1 : DENS +112, VELX +120, PRES +144, GAMC +152
#
    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

spark_shockdetect:
    movsd   %xmm0, %xmm8                  # xmm8 = tiny
    movsd   .Lhalf(%rip), %xmm9           # xmm9  = 0.5
    movsd   .Lm01(%rip),  %xmm10          # xmm10 = -0.1
    movapd  .Labs(%rip),  %xmm12          # xmm12 = |.| mask (both lanes)
    movsd   .Ldblmax(%rip), %xmm13        # xmm13 = DBL_MAX

    mov     %rsi, %r8                     # r8 = &Q(i-1, DENS); advance by 56 per i
    mov     %rdi, %r9                     # loop counter

.Lloop:
    movapd  %xmm13, %xmm0                 # minp = DBL_MAX
    movapd  %xmm13, %xmm1                 # minc = DBL_MAX

    # ---- cell i-1 ----
    minsd   32(%r8), %xmm0                # minp = min(minp, pres(i-1))
    movsd   0(%r8), %xmm2                 # r = dens(i-1)
    maxsd   %xmm8, %xmm2                  # r = (r > tiny) ? r : tiny
    movsd   40(%r8), %xmm3                # gamma(i-1)
    mulsd   32(%r8), %xmm3                # gamma * pres
    divsd   %xmm2, %xmm3                  # / max(r, tiny)
    sqrtsd  %xmm3, %xmm3                  # c = sound speed
    minsd   %xmm3, %xmm1                  # minc = min(minc, c)

    # ---- cell i ----
    minsd   88(%r8), %xmm0
    movsd   56(%r8), %xmm2
    maxsd   %xmm8, %xmm2
    movsd   96(%r8), %xmm3
    mulsd   88(%r8), %xmm3
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm1

    # ---- cell i+1 ----
    minsd   144(%r8), %xmm0
    movsd   112(%r8), %xmm2
    maxsd   %xmm8, %xmm2
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    divsd   %xmm2, %xmm3
    sqrtsd  %xmm3, %xmm3
    minsd   %xmm3, %xmm1

    # divv = 0.5 * (velx(i+1) - velx(i-1))
    movsd   120(%r8), %xmm4
    subsd   8(%r8), %xmm4
    mulsd   %xmm9, %xmm4

    # gradp = |0.5 * (pres(i+1) - pres(i-1))|
    movsd   144(%r8), %xmm5
    subsd   32(%r8), %xmm5
    mulsd   %xmm9, %xmm5
    andpd   %xmm12, %xmm5

    # shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
    xor     %eax, %eax                    # default: 0
    movapd  %xmm0, %xmm6
    mulsd   %xmm9, %xmm6                  # 0.5 * minp
    comisd  %xmm6, %xmm5                  # compare gradp with 0.5*minp
    jae     .Ltest2
    jmp     .Lstore

.Ltest2:
    movapd  %xmm1, %xmm6
    mulsd   %xmm10, %xmm6                 # -(0.1 * minc)
    comisd  %xmm4, %xmm6                  # compare -(0.1*minc) with divv
    jae     .Lone
    jmp     .Lstore

.Lone:
    mov     $1, %eax

.Lstore:
    mov     %rax, (%rdx)
    add     $8, %rdx                      # next shock element
    add     $56, %r8                      # next cell
    dec     %r9
    jne     .Lloop

    ret
    .size   spark_shockdetect, . - spark_shockdetect

    .section .rodata
    .balign 16
.Labs:
    .quad   0x7fffffffffffffff            # abs mask, low lane
    .quad   0x7fffffffffffffff            # abs mask, high lane
    .balign 8
.Lhalf:
    .quad   0x3fe0000000000000            # 0.5
.Lm01:
    .quad   0xbfb999999999999a            # -0.1
.Ldblmax:
    .quad   0x7fefffffffffffff            # DBL_MAX
