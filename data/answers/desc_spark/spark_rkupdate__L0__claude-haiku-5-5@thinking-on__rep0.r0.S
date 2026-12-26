/* spark_rkupdate: x86-64 SysV, GNU as (AT&T syntax). SSE2 scalar only. */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/*
 * Arguments:
 *   rdi = n
 *   rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Register use in the loop:
 *   r8  = a  = s0 + 6*i
 *   r9  = b  = s  + 6*i
 *   r10 = fl = flux + 5*i   (fr = fl + 40 bytes)
 *   xmm8 = r, xmm9 = c1, xmm10 = c2, xmm11 = c3,
 *   xmm12 = smalldens, xmm13 = smalle, xmm14 = 0.5, xmm15 = sign mask
 * Stack: u[0..4] at 0(%rsp)..32(%rsp)
 */
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    subq    $48, %rsp

    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rcx, %r10

    movapd  %xmm0, %xmm8           /* r = dt / dx */
    divsd   %xmm1, %xmm8
    movapd  %xmm2, %xmm9           /* c1 */
    movapd  %xmm3, %xmm10          /* c2 */
    movapd  %xmm4, %xmm11          /* c3 */
    movapd  %xmm5, %xmm12          /* smalldens */
    movapd  %xmm6, %xmm13          /* smalle */
    movsd   .Lhalf(%rip), %xmm14   /* 0.5 */
    movsd   .Lsign(%rip), %xmm15   /* sign-bit mask */

.Lloop:
    movsd   0(%r8), %xmm0          /* ad = a[DENS] */
    movsd   0(%r9), %xmm1          /* bd = b[DENS] */

    /* ---- u[0] ---- */
    movapd  %xmm0, %xmm2           /* u0 = ad */
    movapd  %xmm1, %xmm3           /* us = bd */
    mulsd   %xmm9, %xmm2           /* c1*u0 */
    mulsd   %xmm10, %xmm3          /* c2*us */
    addsd   %xmm3, %xmm2
    movsd   40(%r10), %xmm4        /* fr[0] */
    subsd   0(%r10), %xmm4         /* fr[0] - fl[0] */
    mulsd   %xmm8, %xmm4           /* r*(fr-fl) */
    xorpd   %xmm15, %xmm4          /* -(r*(fr-fl)) */
    mulsd   %xmm11, %xmm4          /* c3*(...) */
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 0(%rsp)

    /* ---- u[1] ---- */
    movsd   8(%r8), %xmm2
    mulsd   %xmm0, %xmm2           /* a[1]*ad */
    movsd   8(%r9), %xmm3
    mulsd   %xmm1, %xmm3           /* b[1]*bd */
    mulsd   %xmm9, %xmm2
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2
    movsd   48(%r10), %xmm4
    subsd   8(%r10), %xmm4
    mulsd   %xmm8, %xmm4
    xorpd   %xmm15, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 8(%rsp)

    /* ---- u[2] ---- */
    movsd   16(%r8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   16(%r9), %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm9, %xmm2
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2
    movsd   56(%r10), %xmm4
    subsd   16(%r10), %xmm4
    mulsd   %xmm8, %xmm4
    xorpd   %xmm15, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 16(%rsp)

    /* ---- u[3] ---- */
    movsd   24(%r8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   24(%r9), %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm9, %xmm2
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2
    movsd   64(%r10), %xmm4
    subsd   24(%r10), %xmm4
    mulsd   %xmm8, %xmm4
    xorpd   %xmm15, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 24(%rsp)

    /* ---- u[4] ---- */
    movsd   32(%r8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   32(%r9), %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   %xmm9, %xmm2
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm2
    movsd   72(%r10), %xmm4
    subsd   32(%r10), %xmm4
    mulsd   %xmm8, %xmm4
    xorpd   %xmm15, %xmm4
    mulsd   %xmm11, %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 32(%rsp)

    /* ---- post-processing ---- */
    movsd   0(%rsp), %xmm0
    maxsd   %xmm12, %xmm0          /* rho = u0 > smalldens ? u0 : smalldens */

    movsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1           /* vx */
    movsd   16(%rsp), %xmm2
    divsd   %xmm0, %xmm2           /* vy */
    movsd   24(%rsp), %xmm3
    divsd   %xmm0, %xmm3           /* vz */
    movsd   32(%rsp), %xmm4
    divsd   %xmm0, %xmm4           /* e */

    movapd  %xmm13, %xmm5
    maxsd   %xmm4, %xmm5           /* e = smalle > e ? smalle : e */

    movapd  %xmm1, %xmm6
    mulsd   %xmm1, %xmm6           /* vx*vx */
    movapd  %xmm2, %xmm7
    mulsd   %xmm2, %xmm7           /* vy*vy */
    addsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7           /* vz*vz */
    addsd   %xmm7, %xmm6
    mulsd   %xmm14, %xmm6          /* 0.5 * (...) */

    movapd  %xmm5, %xmm7
    subsd   %xmm6, %xmm7           /* ei = e - 0.5*(...) */

    movapd  %xmm13, %xmm6
    maxsd   %xmm7, %xmm6           /* eint = smalle > ei ? smalle : ei */

    /* ---- store b[0..5] ---- */
    movsd   %xmm0, 0(%r9)          /* DENS */
    movsd   %xmm1, 8(%r9)          /* VELX */
    movsd   %xmm2, 16(%r9)         /* VELY */
    movsd   %xmm3, 24(%r9)         /* VELZ */
    movsd   %xmm5, 32(%r9)         /* ENER */
    movsd   %xmm6, 40(%r9)         /* EINT */

    addq    $48, %r8
    addq    $48, %r9
    addq    $40, %r10
    decq    %rdi
    jnz     .Lloop

    addq    $48, %rsp

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
.Lsign:
    .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
