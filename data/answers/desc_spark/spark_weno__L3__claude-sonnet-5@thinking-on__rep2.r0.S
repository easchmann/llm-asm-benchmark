/* spark_weno: fifth-order WENO-Z reconstruction */
/* call-id: 513465 */

        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .align 8
c_13_12:  .double 1.0833333333333333
c_025:    .double 0.25
c_eps:    .double 1e-36
c_sixth:  .double 0.16666666666666666
c_5:      .double 5.0
c_7:      .double 7.0
c_11:     .double 11.0
c_01:     .double 0.1
c_06:     .double 0.6
c_03:     .double 0.3
c_1:      .double 1.0
c_0:      .double 0.0

        .section .text
        .globl spark_weno
        .type spark_weno,@function
spark_weno:
        /* rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
           rcx=qm, r8=qp */
        vmovapd %xmm0,%xmm14      /* smalldens */
        vmovapd %xmm1,%xmm15      /* smallpres */

.Louter:
        xorl %r9d,%r9d            /* voffset = 0 */

.Linner:
        vmovsd (%rsi,%r9,1),%xmm0      /* s0 */
        vmovsd 56(%rsi,%r9,1),%xmm1    /* s1 */
        vmovsd 112(%rsi,%r9,1),%xmm2   /* s2 */
        vmovsd 168(%rsi,%r9,1),%xmm3   /* s3 */
        vmovsd 224(%rsi,%r9,1),%xmm4   /* s4 */

        /* ---- b1 -> xmm9 ---- */
        vaddsd %xmm1,%xmm1,%xmm6
        vsubsd %xmm6,%xmm0,%xmm5
        vaddsd %xmm2,%xmm5,%xmm5
        vaddsd %xmm6,%xmm6,%xmm7
        vsubsd %xmm7,%xmm0,%xmm7
        vaddsd %xmm2,%xmm2,%xmm8
        vaddsd %xmm2,%xmm8,%xmm8
        vaddsd %xmm8,%xmm7,%xmm7
        vmulsd %xmm5,%xmm5,%xmm5
        vmulsd %xmm7,%xmm7,%xmm7
        vmovsd c_13_12(%rip),%xmm6
        vmulsd %xmm6,%xmm5,%xmm5
        vmovsd c_025(%rip),%xmm6
        vmulsd %xmm6,%xmm7,%xmm7
        vaddsd %xmm7,%xmm5,%xmm9

        /* ---- b2 -> xmm10 ---- */
        vaddsd %xmm2,%xmm2,%xmm6
        vsubsd %xmm6,%xmm1,%xmm5
        vaddsd %xmm3,%xmm5,%xmm5
        vsubsd %xmm3,%xmm1,%xmm7
        vmulsd %xmm5,%xmm5,%xmm5
        vmulsd %xmm7,%xmm7,%xmm7
        vmovsd c_13_12(%rip),%xmm6
        vmulsd %xmm6,%xmm5,%xmm5
        vmovsd c_025(%rip),%xmm6
        vmulsd %xmm6,%xmm7,%xmm7
        vaddsd %xmm7,%xmm5,%xmm10

        /* ---- b3 -> xmm11 ---- */
        vaddsd %xmm3,%xmm3,%xmm6
        vsubsd %xmm6,%xmm2,%xmm5
        vaddsd %xmm4,%xmm5,%xmm5
        vaddsd %xmm2,%xmm2,%xmm7
        vaddsd %xmm2,%xmm7,%xmm7
        vaddsd %xmm6,%xmm6,%xmm8
        vsubsd %xmm8,%xmm7,%xmm7
        vaddsd %xmm4,%xmm7,%xmm7
        vmulsd %xmm5,%xmm5,%xmm5
        vmulsd %xmm7,%xmm7,%xmm7
        vmovsd c_13_12(%rip),%xmm6
        vmulsd %xmm6,%xmm5,%xmm5
        vmovsd c_025(%rip),%xmm6
        vmulsd %xmm6,%xmm7,%xmm7
        vaddsd %xmm7,%xmm5,%xmm11

        /* ---- tau, c1,c2,c3 ---- */
        vsubsd %xmm11,%xmm9,%xmm5
        vmovapd abs_mask(%rip),%xmm6
        vandpd %xmm6,%xmm5,%xmm5          /* tau */
        vmovsd c_eps(%rip),%xmm6
        vaddsd %xmm6,%xmm9,%xmm7
        vdivsd %xmm7,%xmm5,%xmm7
        vmovsd c_1(%rip),%xmm8
        vaddsd %xmm8,%xmm7,%xmm9           /* c1 */
        vaddsd %xmm6,%xmm10,%xmm7
        vdivsd %xmm7,%xmm5,%xmm7
        vaddsd %xmm8,%xmm7,%xmm10          /* c2 */
        vaddsd %xmm6,%xmm11,%xmm7
        vdivsd %xmm7,%xmm5,%xmm7
        vaddsd %xmm8,%xmm7,%xmm11          /* c3 */

        /* ---- right_raw -> xmm12 ---- */
        vaddsd %xmm0,%xmm0,%xmm8
        vmovsd c_7(%rip),%xmm7
        vmulsd %xmm1,%xmm7,%xmm7
        vsubsd %xmm7,%xmm8,%xmm8
        vmovsd c_11(%rip),%xmm7
        vmulsd %xmm2,%xmm7,%xmm7
        vaddsd %xmm7,%xmm8,%xmm8
        vmovsd c_sixth(%rip),%xmm7
        vmulsd %xmm7,%xmm8,%xmm8
        vmovsd c_01(%rip),%xmm7
        vmulsd %xmm9,%xmm7,%xmm7
        vmulsd %xmm8,%xmm7,%xmm5
        vmovapd %xmm7,%xmm6

        vmovsd c_5(%rip),%xmm7
        vmulsd %xmm2,%xmm7,%xmm7
        vsubsd %xmm1,%xmm7,%xmm8
        vaddsd %xmm3,%xmm3,%xmm7
        vaddsd %xmm7,%xmm8,%xmm8
        vmovsd c_sixth(%rip),%xmm7
        vmulsd %xmm7,%xmm8,%xmm8
        vmovsd c_06(%rip),%xmm7
        vmulsd %xmm10,%xmm7,%xmm7
        vmulsd %xmm8,%xmm7,%xmm8
        vaddsd %xmm8,%xmm5,%xmm5
        vaddsd %xmm7,%xmm6,%xmm6

        vaddsd %xmm2,%xmm2,%xmm8
        vmovsd c_5(%rip),%xmm7
        vmulsd %xmm3,%xmm7,%xmm7
        vaddsd %xmm7,%xmm8,%xmm8
        vsubsd %xmm4,%xmm8,%xmm8
        vmovsd c_sixth(%rip),%xmm7
        vmulsd %xmm7,%xmm8,%xmm8
        vmovsd c_03(%rip),%xmm7
        vmulsd %xmm11,%xmm7,%xmm7
        vmulsd %xmm8,%xmm7,%xmm8
        vaddsd %xmm8,%xmm5,%xmm5
        vaddsd %xmm7,%xmm6,%xmm6

        vdivsd %xmm6,%xmm5,%xmm12

        /* ---- left_raw -> xmm13 ---- */
        vmovsd c_5(%rip),%xmm7
        vmulsd %xmm1,%xmm7,%xmm7
        vsubsd %xmm0,%xmm7,%xmm8
        vaddsd %xmm2,%xmm2,%xmm7
        vaddsd %xmm7,%xmm8,%xmm8
        vmovsd c_sixth(%rip),%xmm7
        vmulsd %xmm7,%xmm8,%xmm8
        vmovsd c_03(%rip),%xmm7
        vmulsd %xmm9,%xmm7,%xmm7
        vmulsd %xmm8,%xmm7,%xmm5
        vmovapd %xmm7,%xmm6

        vaddsd %xmm1,%xmm1,%xmm8
        vmovsd c_5(%rip),%xmm7
        vmulsd %xmm2,%xmm7,%xmm7
        vaddsd %xmm7,%xmm8,%xmm8
        vsubsd %xmm3,%xmm8,%xmm8
        vmovsd c_sixth(%rip),%xmm7
        vmulsd %xmm7,%xmm8,%xmm8
        vmovsd c_06(%rip),%xmm7
        vmulsd %xmm10,%xmm7,%xmm7
        vmulsd %xmm8,%xmm7,%xmm8
        vaddsd %xmm8,%xmm5,%xmm5
        vaddsd %xmm7,%xmm6,%xmm6

        vmovsd c_11(%rip),%xmm7
        vmulsd %xmm2,%xmm7,%xmm7
        vmovsd c_7(%rip),%xmm8
        vmulsd %xmm3,%xmm8,%xmm8
        vsubsd %xmm8,%xmm7,%xmm7
        vaddsd %xmm4,%xmm4,%xmm8
        vaddsd %xmm8,%xmm7,%xmm8
        vmovsd c_sixth(%rip),%xmm7
        vmulsd %xmm7,%xmm8,%xmm8
        vmovsd c_01(%rip),%xmm7
        vmulsd %xmm11,%xmm7,%xmm7
        vmulsd %xmm8,%xmm7,%xmm8
        vaddsd %xmm8,%xmm5,%xmm5
        vaddsd %xmm7,%xmm6,%xmm6

        vdivsd %xmm6,%xmm5,%xmm13

        /* ---- mix with flat, apply monotonicity test ---- */
        vmovsd (%rdx),%xmm5                /* flat_i */
        vmovsd c_1(%rip),%xmm6
        vsubsd %xmm5,%xmm6,%xmm6           /* omf = 1-flat_i */

        vmulsd %xmm5,%xmm12,%xmm7          /* flat_i*right_raw */
        vmulsd %xmm6,%xmm2,%xmm8           /* omf*s2 */
        vaddsd %xmm8,%xmm7,%xmm7           /* face_r */

        vmulsd %xmm5,%xmm13,%xmm8          /* flat_i*left_raw */
        vmulsd %xmm6,%xmm2,%xmm5           /* omf*s2 */
        vaddsd %xmm5,%xmm8,%xmm8           /* face_l */

        vsubsd %xmm2,%xmm7,%xmm5           /* face_r - s2 */
        vsubsd %xmm8,%xmm2,%xmm6           /* s2 - face_l */
        vmulsd %xmm6,%xmm5,%xmm5           /* prod */

        vmovsd c_0(%rip),%xmm6
        vcmpsd $1,%xmm5,%xmm6,%xmm6        /* mask = (0 < prod) */

        vblendvpd %xmm6,%xmm7,%xmm2,%xmm5  /* final right */
        vblendvpd %xmm6,%xmm8,%xmm2,%xmm7  /* final left */

        vmovsd %xmm5,(%r8,%r9,1)           /* qp = right face */
        vmovsd %xmm7,(%rcx,%r9,1)          /* qm = left face */

        addq $8,%r9
        cmpq $56,%r9
        jl .Linner

        /* ---- clamp density/pressure on both faces ---- */
        vmovsd (%r8),%xmm5
        vmaxsd %xmm14,%xmm5,%xmm5
        vmovsd %xmm5,(%r8)

        vmovsd (%rcx),%xmm5
        vmaxsd %xmm14,%xmm5,%xmm5
        vmovsd %xmm5,(%rcx)

        vmovsd 32(%r8),%xmm5
        vmaxsd %xmm15,%xmm5,%xmm5
        vmovsd %xmm5,32(%r8)

        vmovsd 32(%rcx),%xmm5
        vmaxsd %xmm15,%xmm5,%xmm5
        vmovsd %xmm5,32(%rcx)

        addq $56,%rsi
        addq $8,%rdx
        addq $56,%rcx
        addq $56,%r8
        decq %rdi
        jnz .Louter

        ret
        .size spark_weno,.-spark_weno
