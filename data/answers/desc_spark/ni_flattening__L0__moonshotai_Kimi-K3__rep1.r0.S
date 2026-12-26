# ---------------------------------------------------------------------
# void ni_flattening(long n, const double *q, double *flat)
#
# System V AMD64:  rdi = n,  rsi = q,  rdx = flat
#
# q layout: cell i data starts at q[7*(i+2)], fields
#   DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
#
# The loop keeps a moving base pointer r8 = &q[7*(i+2)] (cell i density).
# Offsets (bytes) relative to r8:
#   P(i-2): -80   P(i-1): -24   P(i):  +32   P(i+1): +88   P(i+2): +144
#   vx(i):   +8   vx(i+1): +64  gamma(i): +40
# ---------------------------------------------------------------------

    .text
    .p2align 4
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone                      # nothing to do if n <= 0

    # pre-load constants
    vmovsd  .LC_01(%rip),  %xmm6        # 0.10
    vmovsd  .LC_one(%rip), %xmm7        # 1.0
    vmovsd  .LC_tiny(%rip),%xmm8        # 1e-99
    vmovsd  .LC_085(%rip), %xmm9        # 0.85
    vmovsd  .LC_075(%rip), %xmm10       # 0.75
    vmovsd  .LC_two(%rip), %xmm11       # 2.0
    vmovsd  .LC_abs(%rip), %xmm12       # 0x7fffffffffffffff (abs mask)
    vxorpd  %xmm13, %xmm13, %xmm13      # +0.0

    leaq    112(%rsi), %r8              # &q[14] = &Q(0, DENS)
    movq    %rdx, %r9                   # &flat[0]
    xorl    %ecx, %ecx                  # i = 0

    .p2align 4
.Lloop:
    # dp = |P(i+1) - P(i-1)|
    vmovsd  88(%r8), %xmm0              # P(i+1)
    vsubsd  -24(%r8), %xmm0, %xmm0      # - P(i-1)
    vandpd  %xmm12, %xmm0, %xmm0        # fabs

    # dp2 = |P(i+2) - P(i-2)|
    vmovsd  144(%r8), %xmm1             # P(i+2)
    vsubsd  -80(%r8), %xmm1, %xmm1      # - P(i-2)
    vandpd  %xmm12, %xmm1, %xmm1        # fabs

    # b = dp / max(dp2, 1e-99)
    vmaxsd  %xmm8, %xmm1, %xmm1         # dp2 > 1e-99 ? dp2 : 1e-99
    vdivsd  %xmm1, %xmm0, %xmm3         # b

    # z = dp / (gamma(i) * pres(i))
    vmovsd  40(%r8), %xmm2              # gamma(i)
    vmulsd  32(%r8), %xmm2, %xmm2       # gamma(i) * pres(i)
    vdivsd  %xmm2, %xmm0, %xmm2         # z

    # a = clamp((0.85 - b) / 0.10, 0.0, 1.0)
    vsubsd  %xmm3, %xmm9, %xmm4         # 0.85 - b
    vdivsd  %xmm6, %xmm4, %xmm4         # / 0.10
    vminsd  %xmm7, %xmm4, %xmm4         # a < 1 ? a : 1
    vmaxsd  %xmm13, %xmm4, %xmm4        # a > 0 ? a : 0

    # fz = min((0.75 - z) / 0.50, 1.0)   (*2.0 is exact == /0.5)
    vsubsd  %xmm2, %xmm10, %xmm5        # 0.75 - z
    vmulsd  %xmm11, %xmm5, %xmm5        # * 2.0
    vminsd  %xmm7, %xmm5, %xmm5         # fz < 1 ? fz : 1

    # candidate f = a > fz ? a : fz
    vmaxsd  %xmm5, %xmm4, %xmm5

    # mask = (vx(i+1) < vx(i)) ? all-ones : 0
    vmovsd   64(%r8), %xmm14            # vx(i+1)
    vcmpltsd 8(%r8), %xmm14, %xmm14     # ordered <; NaN -> 0

    # f = mask ? candidate : 1.0;  flat[i] = f < 1 ? f : 1
    vmovapd   %xmm7, %xmm15
    vblendvpd %xmm14, %xmm5, %xmm15, %xmm15
    vminsd    %xmm7, %xmm15, %xmm15

    vmovsd  %xmm15, (%r9)               # flat[i]

    addq    $8, %r9
    addq    $56, %r8                    # next cell (7 doubles)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LC_tiny: .double 1e-99
.LC_085:  .double 0.85
.LC_01:   .double 0.1
.LC_one:  .double 1.0
.LC_075:  .double 0.75
.LC_two:  .double 2.0
.LC_abs:  .quad 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
