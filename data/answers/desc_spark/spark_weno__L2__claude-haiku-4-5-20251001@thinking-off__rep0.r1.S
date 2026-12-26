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
	sub $160, %rsp
	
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
	
	/* Compute cell index in q: q[7*(i+2)+v] */
	/* Load 5 cell values: q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
	mov %r10, %rax
	add $2, %rax		/* cell index = i+2 */
	
	/* q_{i-2}: offset = 7*((i+2)-2) + v = 7*i + v */
	mov %r10, %rcx
	imul $7, %rcx
	add %r11, %rcx
	movsd (%r13,%rcx,1), %xmm2	/* q_{i-2} */
	
	/* q_{i-1}: offset = 7*((i+2)-1) + v = 7*(i+1) + v */
	mov %r10, %rcx
	add $1, %rcx
	imul $7, %rcx
	add %r11, %rcx
	movsd (%r13,%rcx,1), %xmm3	/* q_{i-1} */
	
	/* q_i: offset = 7*(i+2) + v */
	mov %rax, %rcx
	imul $7, %rcx
	add %r11, %rcx
	movsd (%r13,%rcx,1), %xmm4	/* q_i */
	
	/* q_{i+1}: offset = 7*(i+3) + v */
	mov %r10, %rcx
	add $3, %rcx
	imul $7, %rcx
	add %r11, %rcx
	movsd (%r13,%rcx,1), %xmm5	/* q_{i+1} */
	
	/* q_{i+2}: offset = 7*(i+4) + v */
	mov %r10, %rcx
	add $4, %rcx
	imul $7, %rcx
	add %r11, %rcx
	movsd (%r13,%rcx,1), %xmm6	/* q_{i+2} */
	
	/* Compute P1, P2, P3 for right face */
	/* P1 = (1/3) q_{i-2} - (7/6) q_{i-1} + (11/6) q_i */
	movsd %xmm2, %xmm7
	mulsd .Lc1_3(%rip), %xmm7	/* (1/3) q_{i-2} */
	movsd %xmm3, %xmm8
	mulsd .Lc7_6(%rip), %xmm8	/* (7/6) q_{i-1} */
	subsd %xmm8, %xmm7
	movsd %xmm4, %xmm8
	mulsd .Lc11_6(%rip), %xmm8	/* (11/6) q_i */
	addsd %xmm8, %xmm7		/* P1 */
	movsd %xmm7, -24(%rbp)
	
	/* P2 = -(1/6) q_{i-1} + (5/6) q_i + (1/3) q_{i+1} */
	movsd %xmm3, %xmm7
	mulsd .Lc_1_6(%rip), %xmm7	/* -(1/6) q_{i-1} */
	movsd %xmm4, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_i */
	addsd %xmm8, %xmm7
	movsd %xmm5, %xmm8
	mulsd .Lc1_3(%rip), %xmm8	/* (1/3) q_{i+1} */
	addsd %xmm8, %xmm7		/* P2 */
	movsd %xmm7, -32(%rbp)
	
	/* P3 = (1/3) q_i + (5/6) q_{i+1} - (1/6) q_{i+2} */
	movsd %xmm4, %xmm7
	mulsd .Lc1_3(%rip), %xmm7	/* (1/3) q_i */
	movsd %xmm5, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_{i+1} */
	addsd %xmm8, %xmm7
	movsd %xmm6, %xmm8
	mulsd .Lc_1_6(%rip), %xmm8	/* -(1/6) q_{i+2} */
	addsd %xmm8, %xmm7		/* P3 */
	movsd %xmm7, -40(%rbp)
	
	/* Compute M1, M2, M3 for left face */
	/* M1 = -(1/6) q_{i-2} + (5/6) q_{i-1} + (1/3) q_i */
	movsd %xmm2, %xmm7
	mulsd .Lc_1_6(%rip), %xmm7	/* -(1/6) q_{i-2} */
	movsd %xmm3, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_{i-1} */
	addsd %xmm8, %xmm7
	movsd %xmm4, %xmm8
	mulsd .Lc1_3(%rip), %xmm8	/* (1/3) q_i */
	addsd %xmm8, %xmm7		/* M1 */
	movsd %xmm7, -48(%rbp)
	
	/* M2 = (1/3) q_{i-1} + (5/6) q_i - (1/6) q_{i+1} */
	movsd %xmm3, %xmm7
	mulsd .Lc1_3(%rip), %xmm7	/* (1/3) q_{i-1} */
	movsd %xmm4, %xmm8
	mulsd .Lc5_6(%rip), %xmm8	/* (5/6) q_i */
	addsd %xmm8, %xmm7
	movsd %xmm5, %xmm8
	mulsd .Lc_1_6(%rip), %xmm8	/* -(1/6) q_{i+1} */
	addsd %xmm8, %xmm7		/* M2 */
	movsd %xmm7, -56(%rbp)
	
	/* M3 = (11/6) q_i - (7/6) q_{i+1} + (1/3) q_{i+2} */
	movsd %xmm4, %xmm7
	mulsd .Lc11_6(%rip), %xmm7	/* (11/6) q_i */
	movsd %xmm5, %xmm8
	mulsd .Lc7_6(%rip), %xmm8	/* (7/6) q_{i+1} */
	subsd %xmm8, %xmm7
	movsd %xmm6, %xmm8
	mulsd .Lc1_3(%rip), %xmm8	/* (1/3) q_{i+2} */
	addsd %xmm8, %xmm7		/* M3 */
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
	
	/* Sum alphas and normalize for positive weights */
	movsd -104(%rbp), %xmm7
	addsd -112(%rbp), %xmm7
	addsd -120(%rbp), %xmm7		/* sum */
	movsd %xmm7, -128(%rbp)		/* store sum */
	
	movsd -104(%rbp), %xmm8
	divsd -128(%rbp), %xmm8		/* omega_1^+ */
	movsd %xmm8, -104(%rbp)
	movsd -112(%rbp), %xmm8
	divsd -128(%rbp), %xmm8		/* omega_2^+ */
	movsd %xmm8, -112(%rbp)
	movsd -120(%rbp), %xmm8
	divsd -128(%rbp), %xmm8		/* omega_3^+ */
	movsd %xmm8, -120(%rbp)
	
	/* Compute weights for left face (negative) */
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
	movsd %xmm8, -128(%rbp)		/* store sum */
	
	divsd -128(%rbp), %xmm10	/* omega_1^- */
	divsd -128(%rbp), %xmm11	/* omega_2^- */
	divsd -128(%rbp), %xmm12	/* omega_3^- */
	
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
	movsd .Lc1(%rip), %xmm0
	movsd %xmm7, %xmm1
	subsd %xmm1, %xmm0		/* 1 - f */
	mulsd %xmm0, %xmm9
	addsd %xmm9, %xmm8		/* u+ */
	movsd %xmm8, -24(%rbp)
	
	/* Compute u- = f * sum(omega_k^- * M_k) + (1-f) * q_i */
	movsd (%r14,%r10,8), %xmm7	/* flat[i] = f */
	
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
	movsd .Lc1(%rip), %xmm0
	movsd %xmm7, %xmm1
	subsd %xmm1, %xmm0		/* 1 - f */
	mulsd %xmm0, %xmm9
	addsd %xmm9, %xmm8		/* u- */
	movsd %xmm8, -32(%rbp)
	
	/* Check monotonicity: if (u+ - q_i)(q_i - u-) <= 0, set both to q_i */
	movsd -24(%rbp), %xmm8		/* u+ */
	movsd %xmm4, %xmm9		/* q_i */
	subsd %xmm9, %xmm8		/* u+ - q_i */
	
	movsd %xmm4, %xmm9		/* q_i */
	movsd -32(%rbp), %xmm0
	subsd %xmm0, %xmm9		/* q_i - u- */
	
	mulsd %xmm9, %xmm8		/* (u+ - q_i)(q_i - u-) */
	
	xorpd %xmm9, %xmm9
	ucomisd %xmm8, %xmm9		/* compare product with 0 */
	ja .Lmonotone_ok		/* if 0 > product, jump (product is negative) */
	
	/* product <= 0, so set both to q_i */
	movsd %xmm4, -24(%rbp)		/* u+ = q_i */
	movsd %xmm4, -32(%rbp)		/* u- = q_i */
	
.Lmonotone_ok:
	/* Store results in qp and qm */
	mov %r10, %rax
	imul $7, %rax
	add %r11, %rax
	
	movsd -24(%rbp), %xmm8		/* u+ */
	movsd %xmm8, (%rbx,%rax,1)	/* qp[7*i+v] */
	movsd -32(%rbp), %xmm8		/* u- */
	movsd %xmm8, (%r15,%rax,1)	/* qm[7*i+v] */
	
	/* Next variable */
	inc %r11
	jmp .Lvar_loop
	
.Lvar_loop_end:
	/* Apply floor to density and pressure */
	mov %r10, %rax
	imul $7, %rax
	
	/* qp density (variable 0) */
	movsd (%rbx,%rax,1), %xmm7
	movsd -8(%rbp), %xmm8		/* smalldens */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%rbx,%rax,1)
	
	/* qp pressure (variable 4) */
	mov %rax, %rcx
	add $32, %rcx			/* 4 * 8 bytes */
	movsd (%rbx,%rcx,1), %xmm7
	movsd -16(%rbp), %xmm8		/* smallpres */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%rbx,%rcx,1)
	
	/* qm density (variable 0) */
	movsd (%r15,%rax,1), %xmm7
	movsd -8(%rbp), %xmm8		/* smalldens */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%r15,%rax,1)
	
	/* qm pressure (variable 4) */
	movsd (%r15,%rcx,1), %xmm7
	movsd -16(%rbp), %xmm8		/* smallpres */
	maxsd %xmm8, %xmm7
	movsd %xmm7, (%r15,%rcx,1)
	
	/* Next cell */
	inc %r10
	jmp .Lcell_loop
	
.Lcell_loop_end:
	add $160, %rsp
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
