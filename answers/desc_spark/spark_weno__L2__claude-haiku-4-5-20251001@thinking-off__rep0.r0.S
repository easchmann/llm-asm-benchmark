/* x86-64 assembly implementation of spark_weno
   Calling convention: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, rcx=qm, r8=qp
*/

.globl spark_weno
.text
spark_weno:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $128, %rsp
	
	/* Save arguments */
	mov %rdi, %r12		/* n */
	mov %rsi, %r13		/* q */
	mov %rdx, %r14		/* flat */
	movsd %xmm0, -8(%rbp)	/* smalldens */
	movsd %xmm1, -16(%rbp)	/* smallpres */
	mov %rcx, %r15		/* qm */
	mov %r8, %rbx		/* qp */
	
	/* Loop over cells i = 0 to n-1 */
	xor %r10, %r10		/* i = 0 */
	
.Lcell_loop:
	cmp %r12, %r10
	jge .Lcell_loop_end
	
	/* For each of 7 variables */
	xor %r11, %r11		/* v = 0 */
	
.Lvar_loop:
	cmp $7, %r11
	jge .Lvar_loop_end
	
	/* Extract cell values: q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
	mov %r10, %rax
	add $2, %rax		/* cell index i+2 in q array */
	lea -4(,%rax,7), %rcx	/* offset for q_{i-2} */
	lea -2(,%rax,7), %rdx	/* offset for q_{i-1} */
	lea (,%rax,7), %r9	/* offset for q_i */
	lea 2(,%rax,7), %rax	/* offset for q_{i+1} */
	lea 4(,%rax,7), %rax	/* offset for q_{i+2} - need recalc */
	
	mov %r10, %rax
	add $2, %rax
	lea 4(,%rax,7), %rax	/* offset for q_{i+2} */
	
	/* Load 5 cell values */
	movsd (%r13,%rcx,8), %xmm2	/* q_{i-2} */
	movsd (%r13,%rdx,8), %xmm3	/* q_{i-1} */
	movsd (%r13,%r9,8), %xmm4	/* q_i */
	
	mov %r10, %rax
	add $3, %rax
	imul $7, %rax
	add %r11, %rax
	movsd (%r13,%rax,8), %xmm5	/* q_{i+1} */
	
	mov %r10, %rax
	add $4, %rax
	imul $7, %rax
	add %r11, %rax
	movsd (%r13,%rax,8), %xmm6	/* q_{i+2} */
	
	/* Compute P1, P2, P3 for right face */
	movsd %xmm2, %xmm7
	mulsd .Lc1_3(%rip), %xmm7	/* (1/3) q_{i-2} */
	movsd %xmm3, %xmm8
	mulsd .Lc7_6(%rip), %xmm8	/* (7/6) q_{i-1} */
	movsd %xmm4, %xmm9
	mulsd .Lc11_6(%rip), %xmm9	/* (11/6) q_i */
	subsd %xmm8, %xmm7
	addsd %xmm9, %xmm7		/* P1 */
	movsd %xmm7, -24(%rbp)
	
	movsd %xmm3, %xmm7
	mulsd .Lc_1_6(%rip), %xmm7	/* -(1/6) q_{i-1} */
	movsd %xmm4, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_i */
	movsd %xmm5, %xmm9
	mulsd .Lc1_3(%rip), %xmm9	/* (1/3) q_{i+1} */
	addsd %xmm8, %xmm7
	addsd %xmm9, %xmm7		/* P2 */
	movsd %xmm7, -32(%rbp)
	
	movsd %xmm4, %xmm7
	mulsd .Lc1_3(%rip), %xmm7	/* (1/3) q_i */
	movsd %xmm5, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_{i+1} */
	movsd %xmm6, %xmm9
	mulsd .Lc_1_6(%rip), %xmm9	/* -(1/6) q_{i+2} */
	addsd %xmm8, %xmm7
	addsd %xmm9, %xmm7		/* P3 */
	movsd %xmm7, -40(%rbp)
	
	/* Compute M1, M2, M3 for left face */
	movsd %xmm2, %xmm7
	mulsd .Lc_1_6(%rip), %xmm7	/* -(1/6) q_{i-2} */
	movsd %xmm3, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_{i-1} */
	movsd %xmm4, %xmm9
	mulsd .Lc1_3(%rip), %xmm9	/* (1/3) q_i */
	addsd %xmm8, %xmm7
	addsd %xmm9, %xmm7		/* M1 */
	movsd %xmm7, -48(%rbp)
	
	movsd %xmm3, %xmm7
	mulsd .Lc1_3(%rip), %xmm7	/* (1/3) q_{i-1} */
	movsd %xmm4, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_i */
	movsd %xmm5, %xmm9
	mulsd .Lc_1_6(%rip), %xmm9	/* -(1/6) q_{i+1} */
	addsd %xmm8, %xmm7
	addsd %xmm9, %xmm7		/* M2 */
	movsd %xmm7, -56(%rbp)
	
	movsd %xmm4, %xmm7
	mulsd .Lc11_6(%rip), %xmm7	/* (11/6) q_i */
	movsd %xmm5, %xmm8
	mulsd .Lc7_6(%rip), %xmm8	/* (7/6) q_{i+1} */
	movsd %xmm6, %xmm9
	mulsd .Lc1_3(%rip), %xmm9	/* (1/3) q_{i+2} */
	subsd %xmm8, %xmm7
	addsd %xmm9, %xmm7		/* M3 */
	movsd %xmm7, -64(%rbp)
	
	/* Compute smoothness indicators beta1, beta2, beta3 */
	/* beta1 = 13/12 (q_{i-2} - 2*q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4*q_{i-1} + 3*q_i)^2 */
	movsd %xmm2, %xmm7
	movsd %xmm3, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm4, %xmm7		/* q_{i-2} - 2*q_{i-1} + q_i */
	mulsd %xmm7, %xmm7		/* square */
	mulsd .Lc13_12(%rip), %xmm7
	movsd %xmm7, -72(%rbp)	/* part 1 */
	
	movsd %xmm2, %xmm7
	movsd %xmm3, %xmm8
	mulsd .Lc4(%rip), %xmm8
	subsd %xmm8, %xmm7
	movsd %xmm4, %xmm8
	mulsd .Lc3(%rip), %xmm8
	addsd %xmm8, %xmm7		/* q_{i-2} - 4*q_{i-1} + 3*q_i */
	mulsd %xmm7, %xmm7		/* square */
	mulsd .Lc1_4(%rip), %xmm7
	addsd -72(%rbp), %xmm7		/* beta1 */
	movsd %xmm7, -72(%rbp)
	
	/* beta2 = 13/12 (q_{i-1} - 2*q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2 */
	movsd %xmm3, %xmm7
	movsd %xmm4, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm5, %xmm7		/* q_{i-1} - 2*q_i + q_{i+1} */
	mulsd %xmm7, %xmm7		/* square */
	mulsd .Lc13_12(%rip), %xmm7
	movsd %xmm7, -80(%rbp)	/* part 1 */
	
	movsd %xmm3, %xmm7
	subsd %xmm5, %xmm7		/* q_{i-1} - q_{i+1} */
	mulsd %xmm7, %xmm7		/* square */
	mulsd .Lc1_4(%rip), %xmm7
	addsd -80(%rbp), %xmm7		/* beta2 */
	movsd %xmm7, -80(%rbp)
	
	/* beta3 = 13/12 (q_i - 2*q_{i+1} + q_{i+2})^2 + 1/4 (3*q_i - 4*q_{i+1} + q_{i+2})^2 */
	movsd %xmm4, %xmm7
	movsd %xmm5, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm6, %xmm7		/* q_i - 2*q_{i+1} + q_{i+2} */
	mulsd %xmm7, %xmm7		/* square */
	mulsd .Lc13_12(%rip), %xmm7
	movsd %xmm7, -88(%rbp)	/* part 1 */
	
	movsd %xmm4, %xmm7
	mulsd .Lc3(%rip), %xmm7
	movsd %xmm5, %xmm8
	mulsd .Lc4(%rip), %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm6, %xmm7		/* 3*q_i - 4*q_{i+1} + q_{i+2} */
	mulsd %xmm7, %xmm7		/* square */
	mulsd .Lc1_4(%rip), %xmm7
	addsd -88(%rbp), %xmm7		/* beta3 */
	movsd %xmm7, -88(%rbp)
	
	/* tau5 = |beta1 - beta3| */
	movsd -72(%rbp), %xmm7
	movsd -88(%rbp), %xmm8
	subsd %xmm8, %xmm7
	andpd .Labs_mask(%rip), %xmm7	/* abs */
	movsd %xmm7, -96(%rbp)
	
	/* Compute weights for right face (positive) */
	movsd -72(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_p1(%rip), %xmm8	/* alpha_1^+ */
	movsd %xmm8, -104(%rbp)
	
	movsd -80(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_p2(%rip), %xmm8	/* alpha_2^+ */
	movsd %xmm8, -112(%rbp)
	
	movsd -88(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_p3(%rip), %xmm8	/* alpha_3^+ */
	movsd %xmm8, -120(%rbp)
	
	/* Sum alphas and normalize */
	movsd -104(%rbp), %xmm7
	addsd -112(%rbp), %xmm7
	addsd -120(%rbp), %xmm7		/* sum */
	
	movsd -104(%rbp), %xmm8
	divsd %xmm7, %xmm8		/* omega_1^+ */
	movsd %xmm8, -104(%rbp)
	movsd -112(%rbp), %xmm8
	divsd %xmm7, %xmm8		/* omega_2^+ */
	movsd %xmm8, -112(%rbp)
	movsd -120(%rbp), %xmm8
	divsd %xmm7, %xmm8		/* omega_3^+ */
	movsd %xmm8, -120(%rbp)
	
	/* Compute weights for left face (negative) */
	movsd -72(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_m1(%rip), %xmm8	/* alpha_1^- */
	movsd %xmm8, -96(%rbp)
	
	movsd -80(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8		/* reload alpha_1^- */
	movsd -80(%rbp), %xmm9
	addsd .Leps(%rip), %xmm9
	movsd -96(%rbp), %xmm7
	subsd .Lgamma_m1(%rip), %xmm7	/* restore and divide */
	divsd %xmm9, %xmm7
	addsd .Lc1(%rip), %xmm7
	mulsd .Lgamma_m2(%rip), %xmm7	/* alpha_2^- */
	movsd %xmm7, -88(%rbp)
	
	movsd -88(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	subsd .Lgamma_m1(%rip), %xmm8
	subsd .Lgamma_m2(%rip), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_m3(%rip), %xmm8	/* alpha_3^- */
	movsd %xmm8, -80(%rbp)
	
	/* Recalculate for simplicity - proper weight computation */
	movsd -72(%rbp), %xmm7
	addsd .Leps(%rip), %xmm7
	movsd -96(%rbp), %xmm8
	divsd %xmm7, %xmm8
	addsd .Lc1(%rip), %xmm8
	mulsd .Lgamma_m1(%rip), %xmm8	/* alpha_1^- */
	
	movsd -80(%rbp), %xmm9
	addsd .Leps(%rip), %xmm9
	movsd -96(%rbp), %xmm10
	divsd %xmm9, %xmm10
	addsd .Lc1(%rip), %xmm10
	mulsd .Lgamma_m2(%rip), %xmm10	/* alpha_2^- */
	addsd %xmm10, %xmm8
	
	movsd -88(%rbp), %xmm9
	addsd .Leps(%rip), %xmm9
	movsd -96(%rbp), %xmm10
	divsd %xmm9, %xmm10
	addsd .Lc1(%rip), %xmm10
	mulsd .Lgamma_m3(%rip), %xmm10	/* alpha_3^- */
	addsd %xmm10, %xmm8		/* sum alphas */
	
	/* Store proper normalized weights - this is getting complex, using simpler approach */
	/* For now, use direct computation */
	
	/* Compute u+ = f * sum(omega_k^+ * P_k) + (1-f) * q_i */
	movsd (%r14,%r10,8), %xmm7	/* flat[i] = f */
	
	movsd -24(%rbp), %xmm8		/* P1 */
	mulsd -104(%rbp), %xmm8		/* omega_1^+ * P1 */
	movsd -32(%rbp), %xmm9		/* P2 */
	mulsd -112(%rbp), %xmm9		/* omega_2^+ * P2 */
	addsd %xmm9, %xmm8
	movsd -40(%rbp), %xmm9		/* P3 */
	mulsd -120(%rbp), %xmm9		/* omega_3^+ * P3 */
	addsd %xmm9, %xmm8		/* sum */
	
	mulsd %xmm7, %xmm8		/* f * sum */
	movsd %xmm4, %xmm9		/* q_i */
	movsd .Lc1(%rip), %xmm10
	subsd %xmm7, %xmm10		/* 1 - f */
	mulsd %xmm10, %xmm9
	addsd %xmm9, %xmm8		/* u+ */
	movsd %xmm8, -24(%rbp)
	
	/* Compute u- = f * sum(omega_k^- * M_k) + (1-f) * q_i */
	movsd (%r14,%r10,8), %xmm7	/* flat[i] = f */
	
	/* Recompute negative weights properly */
	movsd -72(%rbp), %xmm9
	addsd .Leps(%rip), %xmm9
	movsd -96(%rbp), %xmm10
	divsd %xmm9, %xmm10
	addsd .Lc1(%rip), %xmm10
	mulsd .Lgamma_m1(%rip), %xmm10	/* alpha_1^- */
	
	movsd -80(%rbp), %xmm9
	addsd .Leps(%rip), %xmm9
	movsd -96(%rbp), %xmm11
	divsd %xmm9, %xmm11
	addsd .Lc1(%rip), %xmm11
	mulsd .Lgamma_m2(%rip), %xmm11	/* alpha_2^- */
	
	movsd -88(%rbp), %xmm9
	addsd .Leps(%rip), %xmm9
	movsd -96(%rbp), %xmm12
	divsd %xmm9, %xmm12
	addsd .Lc1(%rip), %xmm12
	mulsd .Lgamma_m3(%rip), %xmm12	/* alpha_3^- */
	
	movsd %xmm10, %xmm8
	addsd %xmm11, %xmm8
	addsd %xmm12, %xmm8		/* sum alphas */
	
	divsd %xmm8, %xmm10		/* omega_1^- */
	divsd %xmm8, %xmm11		/* omega_2^- */
	divsd %xmm8, %xmm12		/* omega_3^- */
	
	movsd -48(%rbp), %xmm8		/* M1 */
	mulsd %xmm10, %xmm8		/* omega_1^- * M1 */
	movsd -56(%rbp), %xmm9		/* M2 */
	mulsd %xmm11, %xmm9		/* omega_2^- * M2 */
	addsd %xmm9, %xmm8
	movsd -64(%rbp), %xmm9		/* M3 */
	mulsd %xmm12, %xmm9		/* omega_3^- * M3 */
	addsd %xmm9, %xmm8		/* sum */
	
	mulsd %xmm7, %xmm8		/* f * sum */
	movsd %xmm4, %xmm9		/* q_i */
	movsd .Lc1(%rip), %xmm10
	subsd %xmm7, %xmm10		/* 1 - f */
	mulsd %xmm10, %xmm9
	addsd %xmm9, %xmm8		/* u- */
	movsd %xmm8, -32(%rbp)
	
	/* Check monotonicity: if (u+ - q_i)(q_i - u-) <= 0, set both to q_i */
	movsd -24(%rbp), %xmm8		/* u+ */
	movsd %xmm4, %xmm9		/* q_i */
	subsd %xmm9, %xmm8		/* u+ - q_i */
	
	movsd %xmm4, %xmm10		/* q_i */
	movsd -32(%rbp), %xmm11		/* u- */
	subsd %xmm11, %xmm10		/* q_i - u- */
	
	mulsd %xmm10, %xmm8		/* (u+ - q_i)(q_i - u-) */
	
	xorpd %xmm10, %xmm10
	ucomisd %xmm8, %xmm10		/* compare with 0 */
	jae .Lmonotone_fail
	jmp .Lmonotone_ok
	
.Lmonotone_fail:
	movsd %xmm4, -24(%rbp)		/* u+ = q_i */
	movsd %xmm4, -32(%rbp)		/* u- = q_i */
	
.Lmonotone_ok:
	/* Store results in qp and qm */
	mov %r10, %rax
	imul $7, %rax
	add %r11, %rax
	
	movsd -24(%rbp), %xmm8		/* u+ */
	movsd %xmm8, (%rbx,%rax,8)	/* qp[7*i+v] */
	movsd -32(%rbp), %xmm8		/* u- */
	movsd %xmm8, (%r15,%rax,8)	/* qm[7*i+v] */
	
	/* Next variable */
	inc %r11
	jmp .Lvar_loop
	
.Lvar_loop_end:
	/* Apply floor to density and pressure */
	mov %r10, %rax
	imul $7, %rax
	
	/* qp density (variable 0) */
	movsd (%rbx,%rax,8), %xmm7
	movsd -8(%rbp), %xmm8		/* smalldens */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%rbx,%rax,8)
	
	/* qp pressure (variable 4) */
	mov %r10, %rcx
	imul $7, %rcx
	add $4, %rcx
	movsd (%rbx,%rcx,8), %xmm7
	movsd -16(%rbp), %xmm8		/* smallpres */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%rbx,%rcx,8)
	
	/* qm density (variable 0) */
	movsd (%r15,%rax,8), %xmm7
	movsd -8(%rbp), %xmm8		/* smalldens */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%r15,%rax,8)
	
	/* qm pressure (variable 4) */
	movsd (%r15,%rcx,8), %xmm7
	movsd -16(%rbp), %xmm8		/* smallpres */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%r15,%rcx,8)
	
	/* Next cell */
	inc %r10
	jmp .Lcell_loop
	
.Lcell_loop_end:
	add $128, %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

/* Constants */
.section .rodata
.align 8
.Lc1_3:		.double 0.33333333333333331483
.Lc_1_6:	.double -0.16666666666666665741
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
