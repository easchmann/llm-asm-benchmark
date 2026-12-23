.file "spark_rkupdate.S"

.text
.globl spark_rkupdate
.type spark_rkupdate, @function

/* 
   Function: spark_rkupdate
   Signature:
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
   System V AMD64 calling convention.
   Arguments:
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
    subq $8, %rsp           /* align stack for local use */

    /* Save scalar constants in callee-saved registers/stack */
    movsd %xmm0, 0(%rsp)    /* dt */
    movsd %xmm3, 8+0(%rsp)  /* will store later */

    /* We'll keep c1, c2, c3, dt_dx on stack for convenience */
    subq $64, %rsp
    movsd %xmm2, 0(%rsp)    /* c1 */
    movsd %xmm3, 8(%rsp)    /* c2 */
    movsd %xmm4, 16(%rsp)   /* c3 */
    movsd %xmm0, 24(%rsp)   /* dt */
    movsd %xmm1, 32(%rsp)   /* dx */
    movsd %xmm5, 40(%rsp)   /* smalldens */
    movsd %xmm6, 48(%rsp)   /* smalle */

    /* Compute dt/dx = dt * (1/dx) */
    movsd 24(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    divsd %xmm1, %xmm0
    mulsd 16(%rsp), %xmm0   /* c3 * dt/dx */
    movsd %xmm0, 56(%rsp)   /* factor = c3*dt/dx */

    /* Initialize loop counter */
    xorl %r8d, %r8d         /* i = 0 */

    /* Loop over cells */
1:  cmp %rdi, %r8
    jae 3f                  /* if i >= n, exit */

    /* Compute addresses:
       s0_ptr = s0 + i*6
       s_ptr  = s  + i*6
       left face  = i      (flux + 5*i)
       right face = i+1    (flux + 5*(i+1))
    */
    mov %r8, %r9
    imul $6, %r9, %r9       /* 6*i */
    leaq (%rsi,%r9,8), %r10 /* s0_ptr */
    leaq (%rdx,%r9,8), %r11 /* s_ptr  */

    /* Load s0 values (6 doubles) */
    movupd (%r10), %xmm0    /* s0[0], s0[1] */
    movupd 16(%r10), %xmm1  /* s0[2], s0[3] */
    movupd 32(%r10), %xmm2  /* s0[4], s0[5] */

    /* Load s values (6 doubles) */
    movupd (%r11), %xmm3    /* s[0], s[1] */
    movupd 16(%r11), %xmm4  /* s[2], s[3] */
    movupd 32(%r11), %xmm5  /* s[4], s[5] */

    /* Load flux left (face i) and right (face i+1) */
    mov %r8, %r12
    imul $5, %r12, %r12
    leaq (%rcx,%r12,8), %r13 /* flux_left */
    leaq 40(%r13), %r14      /* flux_right = flux_left + 5*8 */

    /* Load left flux (5 doubles: index 0..4) */
    movupd (%r13), %xmm6     /* flux[0], flux[1] */
    movupd 16(%r13), %xmm7   /* flux[2], flux[3] */
    movsd 32(%r13), %xmm8    /* flux[4] */

    /* Load right flux */
    movupd (%r14), %xmm9     /* flux[0], flux[1] */
    movupd 16(%r14), %xmm10  /* flux[2], flux[3] */
    movsd 32(%r14), %xmm11   /* flux[4] */

    /* Compute 5 differences: right - left */
    subpd %xmm6, %xmm9       /* diff[0], diff[1] */
    subpd %xmm7, %xmm10      /* diff[2], diff[3] */
    subsd %xmm8, %xmm11      /* diff[4] */

    /* Multiply by factor (c3*dt/dx) */
    movsd 56(%rsp), %xmm12
    mulpd %xmm12, %xmm9
    mulpd %xmm12, %xmm10
    mulsd %xmm12, %xmm11

    /* Compute combination: c1*s0 + c2*s - factor*(fluxR-fluxL) */
    movsd 0(%rsp), %xmm13   /* c1 */
    movsd 8(%rsp), %xmm14   /* c2 */

    /* First two components */
    mulpd %xmm13, %xmm0
    mulpd %xmm14, %xmm3
    addpd %xmm0, %xmm3
    subpd %xmm9, %xmm3      /* result[0], result[1] */

    /* Components 2 and 3 */
    mulpd %xmm13, %xmm1
    mulpd %xmm14, %xmm4
    addpd %xmm1, %xmm4
    subpd %xmm10, %xmm4     /* result[2], result[3] */

    /* Component 4 (energy) */
    mulsd %xmm13, %xmm2
    mulsd %xmm14, %xmm5
    addsd %xmm2, %xmm5
    subsd %xmm11, %xmm5     /* result[4] */

    /* Now we need to produce the 6 stored values:
       density = max(result0, smalldens)
       velocities = result1..3 / density
       total_energy = result4 / density, but at least smalle
       internal_energy = total_energy - 0.5*(vx^2+vy^2+vz^2), at least smalle
    */

    /* Extract density and apply max */
    movapd %xmm3, %xmm6
    movsd %xmm6, %xmm7      /* smooth the copy */
    maxsd 40(%rsp), %xmm7   /* density = max(result0, smalldens) */
    /* Store density in s[0] */
    movsd %xmm7, (%r11)

    /* Compute velocities */
    movsd 8(%r11), %xmm8
    divsd %xmm7, %xmm8      /* vx */
    movsd 16(%r11), %xmm9
    divsd %xmm7, %xmm9      /* vy */
    movsd 24(%r11), %xmm10
    divsd %xmm7, %xmm10     /* vz */

    /* Store velocities */
    movsd %xmm8, 8(%r11)
    movsd %xmm9, 16(%r11)
    movsd %xmm10, 24(%r11)

    /* Total energy = result4 / density, at least smalle */
    movsd 32(%r11), %xmm11
    divsd %xmm7, %xmm11
    maxsd 48(%rsp), %xmm11
    movsd %xmm11, 32(%r11)  /* store total energy */

    /* Internal energy = total - 0.5*(vx^2+vy^2+vz^2) */
    movsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0      /* vx^2 */
    movsd %xmm9, %xmm1
    mulsd %xmm1, %xmm1      /* vy^2 */
    movsd %xmm10, %xmm2
    mulsd %xmm2, %xmm2      /* vz^2 */
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd %xmm0, %xmm12     /* 0.5 * sum, using xmm12=0.5? we need to load 0.5 */
    /* Actually we need 0.5 constant: use 0.5 from stack? use immediate */
    /* Better: load 0.5 into xmm3 and multiply */
    movsd .Lhalf(%rip), %xmm3
    mulsd %xmm0, %xmm3      /* 0.5*(vx^2+vy^2+vz^2) */
    movsd 32(%r11), %xmm4
    subsd %xmm3, %xmm4
    maxsd 48(%rsp), %xmm4
    movsd %xmm4, 40(%r11)   /* internal energy */

    /* Increment i and loop */
    incq %r8
    jmp 1b

3:  addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
.Lhalf:
    .double 0.5
.size spark_rkupdate, .-spark_rkupdate
.section .note.GNU-stack,"",@progbits
