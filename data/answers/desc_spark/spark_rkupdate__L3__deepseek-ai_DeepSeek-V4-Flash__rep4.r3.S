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
    subq $72, %rsp   /* 40 for pushes, 72 for locals = aligned */

    /* Store constants and parameters */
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

    /* half = 0.5 */
    movq $0x3fe0000000000000, %rax
    movq %rax, 64(%rsp)

    /* Loop counter r8 */
    xorl %r8d, %r8d

.Lloop:
    cmp %rdi, %r8
    jae .Ldone

    /* Compute offsets: cell i = i*6 doubles */
    mov %r8, %r9
    imul $6, %r9, %r9
    leaq (%rsi,%r9,8), %r10   /* s0_ptr */
    leaq (%rdx,%r9,8), %r11   /* s_ptr */

    /* Flux offsets: flux starts at i*5 doubles */
    mov %r8, %r12
    imul $5, %r12, %r12
    leaq (%rcx,%r12,8), %r13  /* flux_left (face i) */
    leaq 40(%r13), %r14       /* flux_right (face i+1) */

    /* ---- Load s0 values (6 doubles) ---- */
    movupd (%r10), %xmm0     /* s0[0], s0[1] density, x-vel */
    movupd 16(%r10), %xmm1   /* s0[2], s0[3] y-vel, z-vel */
    movupd 32(%r10), %xmm2   /* s0[4], s0[5] total_energy, internal_energy */

    /* ---- Load s values (6 doubles) ---- */
    movupd (%r11), %xmm3     /* s[0], s[1] density, x-vel */
    movupd 16(%r11), %xmm4   /* s[2], s[3] y-vel, z-vel */
    movupd 32(%r11), %xmm5   /* s[4], s[5] total_energy, internal_energy */

    /* ---- Load flux left (5 doubles) ---- */
    movupd (%r13), %xmm6     /* fluxL[0], fluxL[1] */
    movupd 16(%r13), %xmm7   /* fluxL[2], fluxL[3] */
    movsd 32(%r13), %xmm8    /* fluxL[4] */

    /* ---- Load flux right (5 doubles) ---- */
    movupd (%r14), %xmm9     /* fluxR[0], fluxR[1] */
    movupd 16(%r14), %xmm10  /* fluxR[2], fluxR[3] */
    movsd 32(%r14), %xmm11   /* fluxR[4] */

    /* ---- Compute fluxR - fluxL ---- */
    subpd %xmm6, %xmm9
    subpd %xmm7, %xmm10
    subsd %xmm8, %xmm11

    /* ---- Multiply by factor ---- */
    movsd 56(%rsp), %xmm12
    mulpd %xmm12, %xmm9
    mulpd %xmm12, %xmm10
    mulsd %xmm12, %xmm11

    /* ---- c1*s0 + c2*s - factor*(fluxR-fluxL) ---- */
    movsd 16(%rsp), %xmm13   /* c1 */
    movsd 24(%rsp), %xmm14   /* c2 */

    /* Density and x-momentum */
    mulpd %xmm13, %xmm0
    mulpd %xmm14, %xmm3
    addpd %xmm0, %xmm3
    subpd %xmm9, %xmm3      /* result: density, x-momentum */

    /* y-momentum and z-momentum */
    mulpd %xmm13, %xmm1
    mulpd %xmm14, %xmm4
    addpd %xmm1, %xmm4
    subpd %xmm10, %xmm4     /* result: y-momentum, z-momentum */

    /* Energy */
    mulsd %xmm13, %xmm2
    mulsd %xmm14, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm11, %xmm5     /* result: energy */

    /* ---- Now compute stored values ---- */

    /* new_density = max(result0, smalldens) */
    movsd %xmm3, %xmm15
    maxsd 40(%rsp), %xmm15
    movsd %xmm15, (%r11)    /* store density */

    /* new_vx = momentum_x / new_density */
    movapd %xmm3, %xmm0
    unpckhpd %xmm0, %xmm0   /* put x-momentum in low */
    divsd %xmm15, %xmm0
    movsd %xmm0, 8(%r11)    /* store vx */

    /* new_vy = momentum_y / new_density */
    movapd %xmm4, %xmm1
    movq %xmm1, %rax
    movq %rax, %xmm1
    divsd %xmm15, %xmm1
    movsd %xmm1, 16(%r11)   /* store vy */

    /* new_vz = momentum_z / new_density */
    movapd %xmm4, %xmm2
    unpckhpd %xmm2, %xmm2   /* put z-momentum in low */
    divsd %xmm15, %xmm2
    movsd %xmm2, 24(%r11)   /* store vz */

    /* new_total_energy = max(energy/density, smalle) */
    movsd %xmm5, %xmm3
    divsd %xmm15, %xmm3
    maxsd 48(%rsp), %xmm3
    movsd %xmm3, 32(%r11)   /* store total_energy */

    /* internal_energy = max(total_energy - 0.5*(vx^2+vy^2+vz^2), smalle) */
    mulsd %xmm0, %xmm0      /* vx^2 */
    mulsd %xmm1, %xmm1      /* vy^2 */
    mulsd %xmm2, %xmm2      /* vz^2 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd 64(%rsp), %xmm0   /* * 0.5 */
    subsd %xmm0, %xmm3
    maxsd 48(%rsp), %xmm3
    movsd %xmm3, 40(%r11)   /* store internal_energy */

    incq %r8
    jmp .Lloop

.Ldone:
    addq $72, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
