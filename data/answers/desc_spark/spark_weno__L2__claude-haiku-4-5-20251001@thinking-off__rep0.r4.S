.globl spark_weno
.text
spark_weno:
	push %rbp
	mov %rsp, %rbp
	sub $256, %rsp
	
	/* Arguments (System V x86-64):
	   rdi = n
	   rsi = q
	   rdx = flat
	   xmm0 = smalldens
	   xmm1 = smallpres
	   rcx = qm
	   r8 = qp
	*/
	
	movsd %xmm0, -8(%rbp)		/* smalldens */
	movsd %xmm1, -16(%rbp)		/* smallpres */
	
	xor %r9, %r9			/* i = 0 */
	
.Lcell_loop:
	cmp %rdi, %r9
	jge .Lcell_loop_end
	
	xor %r10, %r10			/* v = 0 */
	
.Lvar_loop:
	cmp $7, %r10
	jge .Lvar_loop_end
	
	/* Load q values for indices i, i+1, i+2, i+3, i+4
	   These correspond to cells i-2, i-1, i, i+1, i+2
	*/
	
	/* q_i-2: index i, q[7*i+v] */
	mov %r9, %rax
	imul $7, %rax
	add %r10, %rax
	shl $3, %rax
	movsd (%rsi,%rax), %xmm2	/* q_{i-2} */
	
	/* q_i-1: index i+1, q[7*(i+1)+v] */
	mov %r9, %rax
	add $1, %rax
	imul $7, %rax
	add %r10, %rax
	shl $3, %rax
	movsd (%rsi,%rax), %xmm3	/* q_{i-1} */
	
	/* q_i: index i+2, q[7*(i+2)+v] */
	mov %r9, %rax
	add $2, %rax
	imul $7, %rax
	add %r10, %rax
	shl $3, %rax
	movsd (%rsi,%rax), %xmm4	/* q_i */
	
	/* q_i+1: index i+3, q[7*(i+3)+v] */
	mov %r9, %rax
	add $3, %rax
	imul $7, %rax
	add %r10, %rax
	shl $3, %rax
	movsd (%rsi,%rax), %xmm5	/* q_{i+1} */
	
	/* q_i+2: index i+4, q[7*(i+4)+v] */
	mov %r9, %rax
	add $4, %rax
	imul $7, %rax
	add %r10, %rax
	shl $3, %rax
	movsd (%rsi,%rax), %xmm6	/* q_{i+2} */
	
	/* Compute P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i */
	movapd %xmm2, %xmm7
	mulsd .Lc1_3(%rip), %xmm7
	movapd %xmm3, %xmm8
	mulsd .Lc7_6(%rip), %xmm8
	subsd %xmm8, %xmm7
	movapd %xmm4, %xmm8
	mulsd .Lc11_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, -24(%rbp)		/* P1 */
	
	/* Compute P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1} */
	movapd %xmm3, %xmm7
	mulsd .Lc1_6(%rip), %xmm7
	movapd %xmm4, %xmm8
	mulsd .Lc5_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm5, %xmm8
	mulsd .Lc1_3(%rip), %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, -32(%rbp)		/* P2 */
	
	/* Compute P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2} */
	movapd %xmm4, %xmm7
	mulsd .Lc1_3(%rip), %xmm7
	movapd %xmm5, %xmm8
	mulsd .Lc5_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm6, %xmm8
	mulsd .Lc1_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, -40(%rbp)		/* P3 */
	
	/* Compute M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i */
	movapd %xmm2, %xmm7
	mulsd .Lc1_6(%rip), %xmm7
	movapd %xmm3, %xmm8
	mulsd .Lc5_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm4, %xmm8
	mulsd .Lc1_3(%rip), %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, -48(%rbp)		/* M1 */
	
	/* Compute M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1} */
	movapd %xmm3, %xmm7
	mulsd .Lc1_3(%rip), %xmm7
	movapd %xmm4, %xmm8
	mulsd .Lc5_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm5, %xmm8
	mulsd .Lc1_6(%rip), %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, -56(%rbp)		/* M2 */
	
	/* Compute M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2} */
	movapd %xmm4, %xmm7
	mulsd .Lc11_6(%rip), %xmm7
	movapd %xmm5, %xmm8
	mulsd .Lc7_6(%rip), %xmm8
	subsd %xmm8, %xmm7
	movapd %xmm6, %xmm8
	mulsd .Lc1_3(%rip), %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, -64(%rbp)		/* M3 */
	
	/* Compute beta1 = 13/12*(q_{i-2} - 2*q_{i-1} + q_i)^2 + 1/4*(q_{i-2} - 4*q_{i-1} + 3*q_i)^2 */
	movapd %xmm2, %xmm7
	movapd %xmm3, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm4, %xmm7		/* q_{i-2} - 2*q_{i-1} + q_i */
	mulsd %xmm7, %xmm7
	mulsd .Lc13_12(%rip), %xmm7
	
	movapd %xmm2, %xmm8
	movapd %xmm3, %xmm9
	mulsd .Lc4(%rip), %xmm9
	subsd %xmm9, %xmm8
	movapd %xmm4, %xmm9
	mulsd .Lc3(%rip), %xmm9
	addsd %xmm9, %xmm8		/* q_{i-2} - 4*q_{i-1} + 3*q_i */
	mulsd %xmm8, %xmm8
	mulsd .Lc1_4(%rip), %xmm8
	addsd %xmm8, %xmm7		/* beta1 */
	movsd %xmm7, -72(%rbp)
	
	/* Compute beta2 = 13/12*(q_{i-1} - 2*q_i + q_{i+1})^2 + 1/4*(q_{i-1} - q_{i+1})^2 */
	movapd %xmm3, %xmm7
	movapd %xmm4, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm5, %xmm7		/* q_{i-1} - 2*q_i + q_{i+1} */
	mulsd %xmm7, %xmm7
	mulsd .Lc13_12(%rip), %xmm7
	
	movapd %xmm3, %xmm8
	subsd %xmm5, %xmm8		/* q_{i-1} - q_{i+1} */
	mulsd %xmm8, %xmm8
	mulsd .Lc1_4(%rip), %xmm8
	addsd %xmm8, %xmm7		/* beta2 */
	movsd %xmm7, -80(%rbp)
	
	/* Compute beta3 = 13/12*(q_i - 2*q_{i+1} + q_{i+2})^2 + 1/4*(3*q_i - 4*q_{i+1} + q_{i+2})^2 */
	movapd %xmm4, %xmm7
	movapd %xmm5, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm6, %xmm7		/* q_i - 2*q_{i+1} + q_{i+2} */
	mulsd %xmm7, %xmm7
	mulsd .Lc13_12(%rip), %xmm7
	
	movapd %xmm4, %xmm8
	mulsd .Lc3(%rip), %xmm8
	movapd %xmm5, %xmm9
	mulsd .Lc4(%rip), %xmm9
	subsd %xmm9, %xmm8
	addsd %xmm6, %xmm8		/* 3*q_i - 4*q_{i+1} + q_{i+2} */
	mulsd %xmm8, %xmm8
	mulsd .Lc1_4(%rip), %xmm8
	addsd %xmm8, %xmm7		/* beta3 */
	movsd %xmm7, -88(%rbp)
	
	/* tau5 = |beta1 - beta3| */
	movsd -72(%rbp), %xmm7
	movsd -88(%rbp), %xmm8
	subsd %xmm8, %xmm7
	andpd .Labs_mask(%rip), %xmm7
	movsd %xmm7, -96(%rbp)
	
	/* Compute weights for right face (positive) */
	/* alpha_1^+ = gamma_1^+ * (1 + tau5 / (beta1 + eps)) */
	movsd -72(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_p1(%rip), %xmm8
	movsd %xmm8, -104(%rbp)
	
	/* alpha_2^+ */
	movsd -80(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_p2(%rip), %xmm8
	movsd %xmm8, -112(%rbp)
	
	/* alpha_3^+ */
	movsd -88(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_p3(%rip), %xmm8
	movsd %xmm8, -120(%rbp)
	
	/* Normalize positive weights */
	movsd -104(%rbp), %xmm7
	addsd -112(%rbp), %xmm7
	addsd -120(%rbp), %xmm7
	movsd %xmm7, -128(%rbp)		/* sum */
	
	movsd -104(%rbp), %xmm7
	divsd -128(%rbp), %xmm7
	movsd %xmm7, -104(%rbp)		/* omega_1^+ */
	
	movsd -112(%rbp), %xmm7
	divsd -128(%rbp), %xmm7
	movsd %xmm7, -112(%rbp)		/* omega_2^+ */
	
	movsd -120(%rbp), %xmm7
	divsd -128(%rbp), %xmm7
	movsd %xmm7, -120(%rbp)		/* omega_3^+ */
	
	/* Compute weights for left face (negative) */
	/* alpha_1^- */
	movsd -72(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_m1(%rip), %xmm8
	movsd %xmm8, -136(%rbp)
	
	/* alpha_2^- */
	movsd -80(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_m2(%rip), %xmm8
	movsd %xmm8, -144(%rbp)
	
	/* alpha_3^- */
	movsd -88(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_m3(%rip), %xmm8
	movsd %xmm8, -152(%rbp)
	
	/* Normalize negative weights */
	movsd -136(%rbp), %xmm7
	addsd -144(%rbp), %xmm7
	addsd -152(%rbp), %xmm7
	movsd %xmm7, -128(%rbp)		/* sum */
	
	movsd -136(%rbp), %xmm7
	divsd -128(%rbp), %xmm7
	movsd %xmm7, -136(%rbp)		/* omega_1^- */
	
	movsd -144(%rbp), %xmm7
	divsd -128(%rbp), %xmm7
	movsd %xmm7, -144(%rbp)		/* omega_2^- */
	
	movsd -152(%rbp), %xmm7
	divsd -128(%rbp), %xmm7
	movsd %xmm7, -152(%rbp)		/* omega_3^- */
	
	/* Load flat[i] */
	movsd (%rdx,%r9,8), %xmm0	/* f = flat[i] */
	
	/* Compute u+ = f * sum(omega_k^+ * P_k) + (1-f) * q_i */
	movsd -24(%rbp), %xmm7		/* P1 */
	mulsd -104(%rbp), %xmm7		/* omega_1^+ * P1 */
	movsd -32(%rbp), %xmm8		/* P2 */
	mulsd -112(%rbp), %xmm8		/* omega_2^+ * P2 */
	addsd %xmm8, %xmm7
	movsd -40(%rbp), %xmm8		/* P3 */
	mulsd -120(%rbp), %xmm8		/* omega_3^+ * P3 */
	addsd %xmm8, %xmm7		/* sum weights */
	
	mulsd %xmm0, %xmm7		/* f * sum */
	movsd .Lc1(%rip), %xmm8
	subsd %xmm0, %xmm8		/* 1 - f */
	movsd %xmm4, %xmm9		/* q_i */
	mulsd %xmm8, %xmm9
	addsd %xmm9, %xmm7		/* u+ */
	movsd %xmm7, -160(%rbp)
	
	/* Compute u- = f * sum(omega_k^- * M_k) + (1-f) * q_i */
	movsd -48(%rbp), %xmm7		/* M1 */
	mulsd -136(%rbp), %xmm7		/* omega_1^- * M1 */
	movsd -56(%rbp), %xmm8		/* M2 */
	mulsd -144(%rbp), %xmm8		/* omega_2^- * M2 */
	addsd %xmm8, %xmm7
	movsd -64(%rbp), %xmm8		/* M3 */
	mulsd -152(%rbp), %xmm8		/* omega_3^- * M3 */
	addsd %xmm8, %xmm7		/* sum weights */
	
	mulsd %xmm0, %xmm7		/* f * sum */
	movsd .Lc1(%rip), %xmm8
	subsd %xmm0, %xmm8		/* 1 - f */
	movsd %xmm4, %xmm9		/* q_i */
	mulsd %xmm8, %xmm9
	addsd %xmm9, %xmm7		/* u- */
	movsd %xmm7, -168(%rbp)
	
	/* Monotonicity check: if (u+ - q_i)(q_i - u-) <= 0, set both to q_i */
	movsd -160(%rbp), %xmm7		/* u+ */
	movsd %xmm4, %xmm8		/* q_i */
	subsd %xmm8, %xmm7		/* u+ - q_i */
	
	movsd %xmm4, %xmm8		/* q_i */
	movsd -168(%rbp), %xmm9		/* u- */
	subsd %xmm9, %xmm8		/* q_i - u- */
	
	mulsd %xmm8, %xmm7		/* (u+ - q_i)(q_i - u-) */
	
	xorpd %xmm8, %xmm8
	ucomisd %xmm8, %xmm7		/* compare product with 0 */
	ja .Lmonotone_ok		/* if product > 0, jump */
	
	/* product <= 0, use q_i for both */
	movsd %xmm4, -160(%rbp)
	movsd %xmm4, -168(%rbp)
	
.Lmonotone_ok:
	/* Store u+ in qp and u- in qm with correct indexing */
	/* qp[7*i+v] and qm[7*i+v] */
	mov %r9, %rax
	imul $7, %rax			/* 7*i */
	add %r10, %rax
	shl $3, %rax			/* byte offset */
	
	movsd -160(%rbp), %xmm7
	movsd %xmm7, (%r8,%rax)		/* qp[7*i+v] */
	
	movsd -168(%rbp), %xmm7
	movsd %xmm7, (%rcx,%rax)	/* qm[7*i+v] */
	
	inc %r10
	jmp .Lvar_loop
	
.Lvar_loop_end:
	/* Apply floors to density (variable 0) and pressure (variable 4) */
	mov %r9, %rax
	imul $7, %rax			/* 7*i */
	shl $3, %rax			/* byte offset base */
	
	/* qp density */
	movsd (%r8,%rax), %xmm7
	movsd -8(%rbp), %xmm8
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%r8,%rax)
	
	/* qp pressure (variable 4, offset 4*8 = 32 bytes) */
	movsd 32(%r8,%rax), %xmm7
	movsd -16(%rbp), %xmm8
	maxsd %xmm8, %xmm7
	movsd %xmm7, 32(%r8,%rax)
	
	/* qm density */
	movsd (%rcx,%rax), %xmm7
	movsd -8(%rbp), %xmm8
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%rcx,%rax)
	
	/* qm pressure */
	movsd 32(%rcx,%rax), %xmm7
	movsd -16(%rbp), %xmm8
	maxsd %xmm8, %xmm7
	movsd %xmm7, 32(%rcx,%rax)
	
	inc %r9
	jmp .Lcell_loop
	
.Lcell_loop_end:
	leave
	ret

.section .rodata
.align 8
.Lc1_3:		.double 0.33333333333333331483
.Lc1_6:		.double 0.16666666666666665741
.Lc5_6:		.double 0.83333333333333337034
.Lc7_6:		.double 1.16666666666666674068
.Lc11_6:	.double 1.83333333333333348136
.Lc13_12:	.double 1.08333333333333335966
.Lc1_4:		.double 0.25
.Lc1:		.double 1.0
.Lc3:		.double 3.0
.Lc4:		.double 4.0
.Leps:		.double 1e-36
.Lgamma_p1:	.double 0.1
.Lgamma_p2:	.double 0.6
.Lgamma_p3:	.double 0.3
.Lgamma_m1:	.double 0.3
.Lgamma_m2:	.double 0.6
.Lgamma_m3:	.double 0.1
.Labs_mask:	.quad 0x7fffffffffffffff
