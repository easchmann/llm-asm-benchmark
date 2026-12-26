    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# Registers on entry:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
#   xmm5 = smalldens, xmm6 = smalle

# CONS off, foff, dst: computes into register dst the updated conserved
# value for component off (byte offset into the cell's state):
#   c1*rho0*s0[off] + c2*rho*s[off] - k*(fluxR - fluxL)
# Uses: xmm9 = rho0, xmm11 = rho, xmm7 = k, xmm2 = c1, xmm3 = c2.
# Clobbers xmm10.
.macro CONS off, foff, dst
    movsd   \off(%rsi), \dst
    mulsd   %xmm9, \dst
    mulsd   %xmm2, \dst
    movsd   \off(%rdx), %xmm10
    mulsd   %xmm11, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, \dst
    movsd   40+\foff(%rcx), %xmm10
    subsd   \foff(%rcx), %xmm10
    mulsd   %xmm7, %xmm10
    subsd   %xmm10, \dst
.endm

spark_rkupdate:
    # k = c3 * (dt / dx)
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    mulsd   %xmm4, %xmm7
    # constant 0.5
    movsd   .Lhalf(%rip), %xmm1

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   (%rsi), %xmm9          # rho0
    movsd   (%rdx), %xmm11         # rho

    # mass: c1*rho0 + c2*rho - k*(FR - FL)
    movapd  %xmm9, %xmm12
    mulsd   %xmm2, %xmm12
    movapd  %xmm11, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm12
    movsd   40(%rcx), %xmm10
    subsd   (%rcx), %xmm10
    mulsd   %xmm7, %xmm10
    subsd   %xmm10, %xmm12
    maxsd   %xmm5, %xmm12          # rhonew = max(mass, smalldens)

    # momenta -> velocities
    CONS    8, 8, %xmm13
    divsd   %xmm12, %xmm13
    CONS    16, 16, %xmm14
    divsd   %xmm12, %xmm14
    CONS    24, 24, %xmm15
    divsd   %xmm12, %xmm15

    # energy
    CONS    32, 32, %xmm8
    divsd   %xmm12, %xmm8
    maxsd   %xmm6, %xmm8           # E = max(E, smalle)

    # kinetic = 0.5*(vx^2+vy^2+vz^2)
    movapd  %xmm13, %xmm0
    mulsd   %xmm13, %xmm0
    movapd  %xmm14, %xmm4
    mulsd   %xmm14, %xmm4
    addsd   %xmm4, %xmm0
    movapd  %xmm15, %xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm0
    mulsd   %xmm1, %xmm0
    movapd  %xmm8, %xmm4
    subsd   %xmm0, %xmm4
    maxsd   %xmm6, %xmm4           # eint = max(E - ke, smalle)

    # store
    movsd   %xmm12, (%rdx)
    movsd   %xmm13, 8(%rdx)
    movsd   %xmm14, 16(%rdx)
    movsd   %xmm15, 24(%rdx)
    movsd   %xmm8, 32(%rdx)
    movsd   %xmm4, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
