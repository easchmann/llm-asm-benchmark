	.text
	.p2align	4
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	movq	%rdi, %r9		/* remaining cells */
	movq	%rsi, %r10		/* q + 56*i = logical cell i-2, var 0 */
	movq	%rcx, %r11		/* qm + 56*i */
	movq	%r8, %rax		/* qp + 56*i */
					/* rdx = flat + 8*i */

.Lspark_cell_loop:
	vmovsd	(%rdx), %xmm14		/* f */
	vmovsd	LC_one(%rip), %xmm15
	vsubsd	%xmm14, %xmm15, %xmm15	/* 1 - f */
	xorl	%r8d, %r8d		/* variable byte offset: 0,8,...,48 */

.Lspark_var_loop:
	vmovsd	  0(%r10,%r8), %xmm8	/* a = q_{i-2} */
	vmovsd	 56(%r10,%r8), %xmm9	/* b = q_{i-1} */
	vmovsd	112(%r10,%r8), %xmm10	/* c = q_i     */
	vmovsd	168(%r10,%r8), %xmm11	/* d = q_{i+1} */
	vmovsd	224(%r10,%r8), %xmm12	/* e = q_{i+2} */

	/* beta1 = 13/12*(a-2b+c)^2 + 1/4*(a-4b+3c)^2 */
	vaddsd	%xmm9, %xmm9, %xmm5
	vsubsd	%xmm5, %xmm8, %xmm5
	vaddsd	%xmm10, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	LC_13_12(%rip), %xmm5, %xmm5
	vmulsd	LC_four(%rip), %xmm9, %xmm3
	vmulsd	LC_three(%rip), %xmm10, %xmm4
	vsubsd	%xmm3, %xmm8, %xmm3
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	LC_quarter(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5

	/* beta2 = 13/12*(b-2c+d)^2 + 1/4*(b-d)^2 */
	vaddsd	%xmm10, %xmm10, %xmm6
	vsubsd	%xmm6, %xmm9, %xmm6
	vaddsd	%xmm11, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	LC_13_12(%rip), %xmm6, %xmm6
	vsubsd	%xmm11, %xmm9, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	LC_quarter(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6

	/* beta3 = 13/12*(c-2d+e)^2 + 1/4*(3c-4d+e)^2 */
	vaddsd	%xmm11, %xmm11, %xmm7
	vsubsd	%xmm7, %xmm10, %xmm7
	vaddsd	%xmm12, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	LC_13_12(%rip), %xmm7, %xmm7
	vmulsd	LC_three(%rip), %xmm10, %xmm3
	vmulsd	LC_four(%rip), %xmm11, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm12, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	LC_quarter(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm7, %xmm7

	/* A_k = 1 + |beta1-beta3|/(beta_k+eps), stored in xmm5:xmm7 */
	vmovapd	%xmm5, %xmm13
	vsubsd	%xmm7, %xmm13, %xmm13
	vandpd	LC_absmask(%rip), %xmm13, %xmm13
	vaddsd	LC_eps(%rip), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm13, %xmm2
	vaddsd	LC_one(%rip), %xmm2, %xmm5
	vaddsd	LC_eps(%rip), %xmm6, %xmm6
	vdivsd	%xmm6, %xmm13, %xmm2
	vaddsd	LC_one(%rip), %xmm2, %xmm6
	vaddsd	LC_eps(%rip), %xmm7, %xmm7
	vdivsd	%xmm7, %xmm13, %xmm2
	vaddsd	LC_one(%rip), %xmm2, %xmm7

	/* denp = .1*A1+.6*A2+.3*A3 ; denm = .3*A1+.6*A2+.1*A3 */
	vmulsd	LC_g1p(%rip), %xmm5, %xmm3
	vmulsd	LC_g2(%rip), %xmm6, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmulsd	LC_g3p(%rip), %xmm7, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmulsd	LC_g3p(%rip), %xmm5, %xmm4
	vmulsd	LC_g2(%rip), %xmm6, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmulsd	LC_g1p(%rip), %xmm7, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	vxorpd	%xmm2, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%r8)	/* qm accumulates sum omega^- M */
	vmovsd	%xmm2, (%rax,%r8)	/* qp accumulates sum omega^+ P */

	/* k=1 */
	vmulsd	LC_1_3(%rip), %xmm8, %xmm2	/* P1 = a/3 - 7b/6 + 11c/6 */
	vmulsd	LC_7_6(%rip), %xmm9, %xmm13
	vsubsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_11_6(%rip), %xmm10, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_g1p(%rip), %xmm5, %xmm13
	vdivsd	%xmm3, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	(%rax,%r8), %xmm13, %xmm13
	vmovsd	%xmm13, (%rax,%r8)
	vmulsd	LC_5_6(%rip), %xmm9, %xmm2	/* M1 = -a/6 + 5b/6 + c/3 */
	vmulsd	LC_1_6(%rip), %xmm8, %xmm13
	vsubsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_1_3(%rip), %xmm10, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_g3p(%rip), %xmm5, %xmm13
	vdivsd	%xmm4, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	(%r11,%r8), %xmm13, %xmm13
	vmovsd	%xmm13, (%r11,%r8)

	/* k=2 */
	vmulsd	LC_5_6(%rip), %xmm10, %xmm2	/* P2 = -b/6 + 5c/6 + d/3 */
	vmulsd	LC_1_6(%rip), %xmm9, %xmm13
	vsubsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_1_3(%rip), %xmm11, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_g2(%rip), %xmm6, %xmm13
	vdivsd	%xmm3, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	(%rax,%r8), %xmm13, %xmm13
	vmovsd	%xmm13, (%rax,%r8)
	vmulsd	LC_1_3(%rip), %xmm9, %xmm2	/* M2 = b/3 + 5c/6 - d/6 */
	vmulsd	LC_5_6(%rip), %xmm10, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_1_6(%rip), %xmm11, %xmm13
	vsubsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_g2(%rip), %xmm6, %xmm13
	vdivsd	%xmm4, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	(%r11,%r8), %xmm13, %xmm13
	vmovsd	%xmm13, (%r11,%r8)

	/* k=3 */
	vmulsd	LC_1_3(%rip), %xmm10, %xmm2	/* P3 = c/3 + 5d/6 - e/6 */
	vmulsd	LC_5_6(%rip), %xmm11, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_1_6(%rip), %xmm12, %xmm13
	vsubsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_g3p(%rip), %xmm7, %xmm13
	vdivsd	%xmm3, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	(%rax,%r8), %xmm13, %xmm13
	vmovsd	%xmm13, (%rax,%r8)
	vmulsd	LC_11_6(%rip), %xmm10, %xmm2	/* M3 = 11c/6 - 7d/6 + e/3 */
	vmulsd	LC_7_6(%rip), %xmm11, %xmm13
	vsubsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_1_3(%rip), %xmm12, %xmm13
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	LC_g1p(%rip), %xmm7, %xmm13
	vdivsd	%xmm4, %xmm13, %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	(%r11,%r8), %xmm13, %xmm13
	vmovsd	%xmm13, (%r11,%r8)

	/* u+ = f*(sum omega+ P) + (1-f)*c ; u- similarly */
	vmulsd	%xmm10, %xmm15, %xmm3		/* (1-f)*c */
	vmovsd	(%rax,%r8), %xmm13
	vmulsd	%xmm14, %xmm13, %xmm13
	vaddsd	%xmm3, %xmm13, %xmm13		/* u+ */
	vmovsd	(%r11,%r8), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2		/* u- */

	/* if (u+ - c)*(c - u-) <= 0, set both to c */
	vsubsd	%xmm10, %xmm13, %xmm5
	vsubsd	%xmm2, %xmm10, %xmm4
	vmulsd	%xmm4, %xmm5, %xmm5
	vxorpd	%xmm4, %xmm4, %xmm4
	vucomisd	%xmm4, %xmm5
	ja	.Lspark_keep_raw
	vmovapd	%xmm10, %xmm2
	vmovapd	%xmm10, %xmm13
.Lspark_keep_raw:
	testq	%r8, %r8
	je	.Lspark_floor_rho
	cmpq	$32, %r8
	je	.Lspark_floor_p
.Lspark_store_var:
	vmovsd	%xmm2, (%r11,%r8)		/* qm: u- */
	vmovsd	%xmm13, (%rax,%r8)		/* qp: u+ */
	addq	$8, %r8
	cmpq	$56, %r8
	jb	.Lspark_var_loop
	jmp	.Lspark_next_cell

.Lspark_floor_rho:
	vmaxsd	%xmm0, %xmm2, %xmm2
	vmaxsd	%xmm0, %xmm13, %xmm13
	jmp	.Lspark_store_var
.Lspark_floor_p:
	vmaxsd	%xmm1, %xmm2, %xmm2
	vmaxsd	%xmm1, %xmm13, %xmm13
	jmp	.Lspark_store_var

.Lspark_next_cell:
	addq	$8, %rdx
	addq	$56, %r10
	addq	$56, %r11
	addq	$56, %rax
	decq	%r9
	jne	.Lspark_cell_loop

	vzeroupper
	ret
	.size	spark_weno, .-spark_weno

	.section	.rodata
	.p2align	3
LC_one:      .double 1.0
LC_two:      .double 2.0
LC_three:    .double 3.0
LC_four:     .double 4.0
LC_1_3:      .double 0.33333333333333333333333333333333333333333333333333
LC_1_6:      .double 0.16666666666666666666666666666666666666666666666667
LC_5_6:      .double 0.83333333333333333333333333333333333333333333333333
LC_7_6:      .double 1.16666666666666666666666666666666666666666666666667
LC_11_6:     .double 1.83333333333333333333333333333333333333333333333333
LC_13_12:    .double 1.08333333333333333333333333333333333333333333333333
LC_quarter:  .double 0.25
LC_eps:      .double 1.0e-36
LC_g1p:      .double 0.1
LC_g2:       .double 0.6
LC_g3p:      .double 0.3
	.p2align	4
LC_absmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
