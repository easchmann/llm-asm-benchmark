	.globl gemver
	.type gemver, @function
	.text

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$16, %rsp

	# Save arguments
	# %rdi=n, %xmm0=alpha, %xmm1=beta
	# %rsi=A, %rdx=u1, %rcx=v1, %r8=u2, %r9=v2
	# [rbp+16]=w, [rbp+24]=x, [rbp+32]=y, [rbp+40]=z
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15
	movq	%r8, %rbx
	movq	%r9, %r11
	movsd	%xmm0, -64(%rbp)
	movsd	%xmm1, -72(%rbp)
	movq	24(%rbp), %r10

	# ==== Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ====
	xorl	%ecx, %ecx
.Lp1_outer:
	cmpq	%r12, %rcx
	jge	.Lp1_done

	movq	%r12, %r9
	imulq	%rcx, %r9
	leaq	(%r13, %r9, 8), %r9

	movsd	(%r14, %rcx, 8), %xmm0
	movsd	(%rbx, %rcx, 8), %xmm1

	xorl	%edx, %edx
.Lp1_inner:
	cmpq	%r12, %rdx
	jge	.Lp1_row_done
	leaq	8(%rdx), %rax
	cmpq	%r12, %rax
	ja	.Lp1_scalar

	vmovupd	(%r15, %rdx, 8), %ymm2
	vmovupd	(%r11, %rdx, 8), %ymm3
	vbroadcastsd	%xmm0, %ymm4
	vbroadcastsd	%xmm1, %ymm5
	vmulpd	%ymm2, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm5, %ymm4
	vmovupd	(%r9, %rdx, 8), %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vmovupd	%ymm6, (%r9, %rdx, 8)

	addq	$8, %rdx
	jmp	.Lp1_inner

.Lp1_scalar:
.Lp1_scalar_loop:
	cmpq	%r12, %rdx
	jge	.Lp1_row_done
	movsd	(%r15, %rdx, 8), %xmm2
	movsd	(%r11, %rdx, 8), %xmm3
	vmulpd	%xmm2, %xmm0, %xmm2
	vmulpd	%xmm3, %xmm1, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm2
	vaddsd	(%r9, %rdx, 8), %xmm2, %xmm2
	movsd	%xmm2, (%r9, %rdx, 8)
	addq	$1, %rdx
	jmp	.Lp1_scalar_loop

.Lp1_row_done:
	incl	%ecx
	jmp	.Lp1_outer
.Lp1_done:

	# ==== Phase 2: x[i] += beta * sum_j A[j][i] * y[j] ====
	movsd	-72(%rbp), %xmm0
	movq	32(%rbp), %r9

	xorl	%ecx, %ecx
.Lp2_outer:
	cmpq	%r12, %rcx
	jge	.Lp2_done

	movsd	(%r9, %rcx, 8), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vbroadcastsd	%xmm1, %ymm1

	movq	%r12, %r11
	imulq	%rcx, %r11
	leaq	(%r13, %r11, 8), %r11

	xorl	%edx, %edx
.Lp2_inner:
	cmpq	%r12, %rdx
	jge	.Lp2_row_done
	leaq	8(%rdx), %rax
	cmpq	%r12, %rax
	ja	.Lp2_scalar

	vmovupd	(%r11, %rdx, 8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vmovupd	(%r10, %rdx, 8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10, %rdx, 8)

	addq	$8, %rdx
	jmp	.Lp2_inner

.Lp2_scalar:
.Lp2_scalar_loop:
	cmpq	%r12, %rdx
	jge	.Lp2_row_done
	movsd	(%r11, %rdx, 8), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm2
	vaddsd	(%r10, %rdx, 8), %xmm2, %xmm2
	movsd	%xmm2, (%r10, %rdx, 8)
	addq	$1, %rdx
	jmp	.Lp2_scalar_loop

.Lp2_row_done:
	incl	%ecx
	jmp	.Lp2_outer
.Lp2_done:

	# ==== Phase 3: x[i] += z[i] ====
	movq	40(%rbp), %r9
	xorl	%ecx, %ecx
.Lp3_inner:
	cmpq	%r12, %rcx
	jge	.Lp3_done
	leaq	8(%rcx), %rax
	cmpq	%r12, %rax
	ja	.Lp3_scalar

	vmovupd	(%r10, %rcx, 8), %ymm0
	vmovupd	(%r9, %rcx, 8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10, %rcx, 8)

	addq	$8, %rcx
	jmp	.Lp3_inner

.Lp3_scalar:
.Lp3_scalar_loop:
	cmpq	%r12, %rcx
	jge	.Lp3_done
	movsd	(%r9, %rcx, 8), %xmm0
	vaddsd	(%r10, %rcx, 8), %xmm0, %xmm0
	movsd	%xmm0, (%r10, %rcx, 8)
	addq	$1, %rcx
	jmp	.Lp3_scalar_loop
.Lp3_done:

	# ==== Phase 4: w[i] += alpha * sum_j A[i][j] * x[j] ====
	movsd	-64(%rbp), %xmm0
	movq	16(%rbp), %r9

	xorl	%ecx, %ecx
.Lp4_outer:
	cmpq	%r12, %rcx
	jge	.Lp4_done

	movq	%r12, %r11
	imulq	%rcx, %r11
	leaq	(%r13, %r11, 8), %r11

	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%xmm3, %xmm3, %xmm3

	xorl	%edx, %edx
.Lp4_inner:
	cmpq	%r12, %rdx
	jge	.Lp4_dot_done
	leaq	8(%rdx), %rax
	cmpq	%r12, %rax
	ja	.Lp4_scalar

	vmovupd	(%r11, %rdx, 8), %ymm4
	vmovupd	(%r10, %rdx, 8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	addq	$8, %rdx
	jmp	.Lp4_inner

.Lp4_scalar:
.Lp4_scalar_loop:
	cmpq	%r12, %rdx
	jge	.Lp4_dot_done
	movsd	(%r11, %rdx, 8), %xmm4
	movsd	(%r10, %rdx, 8), %xmm5
	vmulpd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3
	addq	$1, %rdx
	jmp	.Lp4_scalar_loop

.Lp4_dot_done:
	vaddsd	%xmm3, %xmm2, %xmm2
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	movhlps	%xmm2, %xmm3
	vaddps	%xmm3, %xmm2, %xmm2
	shufps	$1, %xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulpd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r9, %rcx, 8), %xmm2, %xmm2
	movsd	%xmm2, (%r9, %rcx, 8)

	incl	%ecx
	jmp	.Lp4_outer
.Lp4_done:

	# Epilogue
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
