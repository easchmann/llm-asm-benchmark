.file "spark_rkupdate.S"

.text
.globl spark_rkupdate
.type spark_rkupdate, @function

/*
   void spark_rkupdate(long n,
                       const double *s0,
                       double *s,
                       const double *flux,
                       double dt,
                       double dx,
                       double c1,
                       double c2,
                       double c3,
                       double smalldens,
                       double smalle)
   rdi = n
   rsi = s0
   rdx = s
   rcx = flux
   xmm0 = dt
   xmm1 = dx
   xmm2 = c1
   xmm3 = c2
   xmm4 = c3
   xmm5 = smalldens
   xmm6 = smalle
*/
spark_rkupdate:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* We've pushed 5 regs => 40 bytes, stack was 8 mod 16 before calls,
       after 5 pushes it's 8+40=48 mod16 = 0, so aligned.
       We'll allocate 64 bytes for locals => 64 mod16 = 0, keep aligned. */
    subq $64, %rsp

    /* Save original s0 pointer and s pointer maybe not needed, but keep in registers.
       We'll keep rsi, rdx, rcx as base pointers and use r8 as index. */

    /* Save dt, dx, c1, c2, c3, smalldens, smalle, and factor */
    movsd %xmm0, 0(%rsp)    /* dt */
    movsd %xmm1, 8(%rsp)    /* dx */
    movsd %xmm2, 16(%rsp)   /* c1 */
    movsd %xmm3, 24(%rsp)   /* c2 */
    movsd %xmm4, 32(%rsp)   /* c3 */
    movsd %xmm5, 40(%rsp)   /* smalldens */
    movsd %xmm6, 48(%rsp)   /* smalle */

    /* factor = c3 * dt / dx */
    movsd 0(%rsp), %xmm0
    divsd 8(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)   /* factor */

    /* Loop counter */
    xorl %r8d, %r8d

1:
    cmp %rdi, %r8
    jae 3f

    /* Compute base offsets (i*6*8 and i*5*8) */
    mov %r8, %r9
    imul $6, %r9, %r9
    leaq (%rsi,%r9,8), %r10   /* s0_ptr */
    leaq (%rdx,%r9,8), %r11   /* s_ptr */

    mov %r8, %r12
    imul $5, %r12, %r12
    leaq (%rcx,%r12,8), %r13  /* flux_left */
    leaq 40(%r13), %r14       /* flux_right */

    /* Load s0 values */
    movupd (%r10), %xmm0      /* s0[0], s0[1] */
    movupd 16(%r10), %xmm1    /* s0[2], s0[3] */
    movupd 32(%r10), %xmm2    /* s0[4], s0[5] */

    /* Load s values */
    movupd (%r11), %xmm3      /* s[0], s[1] */
    movupd 16(%r11), %xmm4    /* s[2], s[3] */
    movupd 32(%r11), %xmm5    /* s[4], s[5] */

    /* Load flux left (5 doubles) */
    movupd (%r13), %xmm6      /* fluxL[0], fluxL[1] */
    movupd 16(%r13), %xmm7    /* fluxL[2], fluxL[3] */
    movsd 32(%r13), %xmm8     /* fluxL[4] */

    /* Load flux right (5 doubles) */
    movupd (%r14), %xmm9      /* fluxR[0], fluxR[1] */
    movupd 16(%r14), %xmm10   /* fluxR[2], fluxR[3] */
    movsd 32(%r14), %xmm11    /* fluxR[4] */

    /* Compute right - left */
    subpd %xmm6, %xmm9
    subpd %xmm7, %xmm10
    subsd %xmm8, %xmm11

    /* Multiply by factor */
    movsd 56(%rsp), %xmm12
    mulpd %xmm12, %xmm9
    mulpd %xmm12, %xmm10
    mulsd %xmm12, %xmm11

    /* c1*s0 + c2*s - factor*(fluxR-fluxL) */
    movsd 16(%rsp), %xmm13   /* c1 */
    movsd 24(%rsp), %xmm14   /* c2 */

    /* First pair: density, x-momentum */
    mulpd %xmm13, %xmm0
    mulpd %xmm14, %xmm3
    addpd %xmm0, %xmm3
    subpd %xmm9, %xmm3

    /* Second pair: y, z momentum */
    mulpd %xmm13, %xmm1
    mulpd %xmm14, %xmm4
    addpd %xmm1, %xmm4
    subpd %xmm10, %xmm4

    /* Energy */
    mulsd %xmm13, %xmm2
    mulsd %xmm14, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm11, %xmm5

    /* Now compute stored values */

    /* density = max(result0, smalldens) */
    movsd %xmm3, %xmm7
    maxsd 40(%rsp), %xmm7
    movsd %xmm7, (%r11)

    /* velocities = momentum / density */
    movsd 8(%r11), %xmm8
    divsd %xmm7, %xmm8
    movsd %xmm8, 8(%r11)

    movsd 16(%r11), %xmm9
    divsd %xmm7, %xmm9
    movsd %xmm9, 16(%r11)

    movsd 24(%r11), %xmm10
    divsd %xmm7, %xmm10
    movsd %xmm10, 24(%r11)

    /* total_energy = energy / density, at least smalle */
    movsd 32(%r11), %xmm11
    divsd %xmm7, %xmm11
    maxsd 48(%rsp), %xmm11
    movsd %xmm11, 32(%r11)

    /* internal energy = total_energy - 0.5*(vx^2+vy^2+vz^2), at least smalle */
    movsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd %xmm9, %xmm1
    mulsd %xmm1, %xmm1
    movsd %xmm10, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0

    movsd .Lhalf(%rip), %xmm3
    mulsd %xmm0, %xmm3
    movsd 32(%r11), %xmm4
    subsd %xmm3, %xmm4
    maxsd 48(%rsp), %xmm4
    movsd %xmm4, 40(%r11)

    incq %r8
    jmp 1b

3:
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.Lhalf:
    .double 0.5

.section .note.GNU-stack,"",@progbits
