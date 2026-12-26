    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

# Arguments (System V):
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
#   xmm5 = smalldens, xmm6 = smalle
#
# Registers held across the loop:
#   xmm0 = theta, xmm1 = dx, xmm2 = a, xmm3 = b,
#   xmm5 = rho_min, xmm6 = e_min
#
# Each cell computes U = a*U0 + b*Us - theta*DF.
# This equals a*U0 + b*Us + theta*(-DF) exactly.

# COMP: conservative component v, divided by rho+ (held in xmm9).
#   sv = byte offset of v in s0/s, fv = byte offset of v in a flux face.
.macro COMP sv, fv, out
    movsd   \sv(%rsi), %xmm10
    mulsd   %xmm7, %xmm10           # rho0 * w0
    mulsd   %xmm2, %xmm10           # a * U0
    movsd   \sv(%rdx), %xmm11
    mulsd   %xmm8, %xmm11           # rhos * ws
    mulsd   %xmm3, %xmm11           # b * Us
    addsd   %xmm11, %xmm10
    movsd   40+\fv(%rcx), %xmm11    # F+
    subsd   \fv(%rcx), %xmm11       # F+ - F-
    divsd   %xmm1, %xmm11           # DF
    mulsd   %xmm0, %xmm11           # theta * DF
    subsd   %xmm11, %xmm10          # U~
    divsd   %xmm9, %xmm10           # U~ / rho+
    movapd  %xmm10, \out
.endm

spark_rkupdate:
    mulsd   %xmm0, %xmm4            # c3 * dt
    movapd  %xmm4, %xmm0            # theta
    movsd   .Lhalf(%rip), %xmm4     # 0.5 (reloaded per cell below)

.Lloop:
    # Density
    movsd   (%rsi), %xmm7           # rho0
    movsd   (%rdx), %xmm8           # rhos
    movapd  %xmm7, %xmm9
    mulsd   %xmm2, %xmm9            # a*rho0
    movapd  %xmm8, %xmm10
    mulsd   %xmm3, %xmm10           # b*rhos
    addsd   %xmm10, %xmm9
    movsd   40(%rcx), %xmm10
    subsd   (%rcx), %xmm10
    divsd   %xmm1, %xmm10
    mulsd   %xmm0, %xmm10
    subsd   %xmm10, %xmm9           # rho~
    maxsd   %xmm5, %xmm9            # rho+ = max(rho~, rho_min)

    COMP    8,  8,  %xmm12          # ux
    COMP    16, 16, %xmm13          # uy
    COMP    24, 24, %xmm14          # uz
    COMP    32, 32, %xmm15          # E~/rho+

    maxsd   %xmm6, %xmm15           # q+ = max(e_min, E~/rho+)

    # k = 0.5*(ux^2 + uy^2 + uz^2)
    movapd  %xmm12, %xmm10
    mulsd   %xmm12, %xmm10
    movapd  %xmm13, %xmm11
    mulsd   %xmm13, %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm14, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lhalf(%rip), %xmm10

    movapd  %xmm15, %xmm11
    subsd   %xmm10, %xmm11          # q+ - k+
    maxsd   %xmm6, %xmm11           # e+ = max(e_min, q+ - k+)

    movsd   %xmm9,  (%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm15, 32(%rdx)
    movsd   %xmm11, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
