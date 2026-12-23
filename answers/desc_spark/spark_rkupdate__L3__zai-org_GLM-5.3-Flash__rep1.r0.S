# spark_rkupdate — GNU assembler, AT&T syntax, x86-64 Linux (System V ABI)
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smale)
#
# Args on entry (System V):
#   rdi   = n
#   rsi   = s0
#   rdx   = s
#   rcx   = flux
#   xmm0  = dt
#   xmm1  = dx
#   xmm2  = c1
#   xmm3  = c2
#   xmm4  = c3
#   xmm5  = smalldens
#   xmm6  = smalle        (callee-saved in SysV -> saved/restored on stack)
#
# Register usage in loop:
#   xmm0 = k = c3 * dt / dx
#   xmm2 = c1, xmm3 = c2, xmm5 = smalldens
#   xmm7 = new density (kept across the cell update)
#   xmm1, xmm4, xmm6 = scratch
#
# Per cell i:
#   fl = flux + 5*i, fr = flux + 5*(i+1)
#   newrho = max(c1*s0rho + c2*rho - k*(fr_mass - fl_mass), smalldens)
#   mom_x  = c1*(s0rho*s0vx) + c2*(rho*vx) - k*(fr_xmom - fl_xmom)   (same for y,z)
#   Econs  = c1*(s0rho*s0E)  + c2*(rho*E)  - k*(fr_energy - fl_energy)
#   vx' = mom_x/newrho, vy' = mom_y/newrho, vz' = mom_z/newrho
#   E'  = max(Econs/newrho, smalle)
#   e'  = max(E' - (vx'^2+vy'^2+vz'^2)/2, smalle)
#
# The raw conserved momenta/energy are staged in s[1..4] before being
# overwritten by the final per-mass values; s[5] (internal energy) is
# never read.

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function
spark_rkupdate:
    subq    $16, %rsp
    movsd   %xmm6, (%rsp)            /* save callee-saved xmm6 (smalle) */

    /* k = c3 * dt / dx */
    divsd   %xmm1, %xmm0             /* xmm0 = dt/dx */
    mulsd   %xmm4, %xmm0             /* xmm0 = c3*dt/dx = k */

.Lloop:
    /* ---- mass (density) ---- */
    movsd   (%rsi), %xmm7            /* s0rho */
    mulsd   %xmm2, %xmm7             /* c1*s0rho */
    movsd   (%rdx), %xmm6            /* rho */
    mulsd   %xmm3, %xmm6             /* c2*rho */
    addsd   %xmm6, %xmm7
    movsd   40(%rcx), %xmm1          /* right-face mass flux */
    subsd   (%rcx), %xmm1            /* R - L */
    mulsd   %xmm0, %xmm1             /* k*(R-L) */
    subsd   %xmm1, %xmm7
    maxsd   %xmm5, %xmm7             /* newrho = max(mass, smalldens) */

    /* ---- x-momentum (staged in s[1]) ---- */
    movsd   8(%rsi), %xmm6           /* s0vx */
    mulsd   (%rsi), %xmm6            /* s0rho*s0vx */
    mulsd   %xmm2, %xmm6
    movsd   8(%rdx), %xmm1           /* vx */
    mulsd   (%rdx), %xmm1            /* rho*vx */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm6
    movsd   48(%rcx), %xmm4          /* right-face x-momentum flux */
    subsd   8(%rcx), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm6
    movsd   %xmm6, 8(%rdx)

    /* ---- y-momentum (staged in s[2]) ---- */
    movsd   16(%rsi), %xmm6
    mulsd   (%rsi), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   16(%rdx), %xmm1
    mulsd   (%rdx), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm6
    movsd   56(%rcx), %xmm4
    subsd   16(%rcx), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm6
    movsd   %xmm6, 16(%rdx)

    /* ---- z-momentum (staged in s[3]) ---- */
    movsd   24(%rsi), %xmm6
    mulsd   (%rsi), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   24(%rdx), %xmm1
    mulsd   (%rdx), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm6
    movsd   64(%rcx), %xmm4
    subsd   24(%rcx), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm6
    movsd   %xmm6, 24(%rdx)

    /* ---- conserved total energy (staged in s[4]) ---- */
    movsd   32(%rsi), %xmm6          /* s0E */
    mulsd   (%rsi), %xmm6            /* s0rho*s0E */
    mulsd   %xmm2, %xmm6
    movsd   32(%rdx), %xmm1          /* E */
    mulsd   (%rdx), %xmm1            /* rho*E */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm6
    movsd   72(%rcx), %xmm4          /* right-face energy flux */
    subsd   32(%rcx), %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm6
    movsd   %xmm6, 32(%rdx)

    /* ---- new velocities: momentum / newrho ---- */
    movsd   8(%rdx), %xmm1
    divsd   %xmm7, %xmm1
    movsd   %xmm1, 8(%rdx)           /* vx' */
    movsd   16(%rdx), %xmm1
    divsd   %xmm7, %xmm1
    movsd   %xmm1, 16(%rdx)          /* vy' */
    movsd   24(%rdx), %xmm1
    divsd   %xmm7, %xmm1
    movsd   %xmm1, 24(%rdx)          /* vz' */

    /* ---- new total energy per mass: max(Econs/newrho, smalle) ---- */
    movsd   32(%rdx), %xmm1
    divsd   %xmm7, %xmm1
    movsd   (%rsp), %xmm6            /* smalle */
    maxsd   %xmm6, %xmm1
    movsd   %xmm1, 32(%rdx)          /* E' */

    /* ---- new internal energy: max(E' - |v'|^2/2, smalle) ---- */
    movsd   8(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%rdx), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm1
    movsd   24(%rdx), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm1             /* |v'|^2 */
    movl    $2, %eax
    cvtsi2sd %eax, %xmm4             /* 2.0 */
    divsd   %xmm4, %xmm1             /* |v'|^2 / 2 */
    movsd   32(%rdx), %xmm6          /* E' */
    subsd   %xmm1, %xmm6
    movsd   (%rsp), %xmm4            /* smalle */
    maxsd   %xmm4, %xmm6
    movsd   %xmm6, 40(%rdx)          /* e' */

    /* ---- store new density ---- */
    movsd   %xmm7, (%rdx)

    /* ---- advance pointers, loop ---- */
    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    subq    $1, %rdi
    jne     .Lloop

    movsd   (%rsp), %xmm6            /* restore callee-saved xmm6 */
    addq    $16, %rsp
    ret
    .size spark_rkupdate, .-spark_rkupdate
