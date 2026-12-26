	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	movq	16(%rbp), %r12
	movq	24(%rbp), %r13
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	movsd	%xmm0, 64(%rsp)
	movsd	%xmm1, 72(%rsp)

	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq	$0, %rax
.Lp1i:
	cmpq	%rdi, %rax
	je	.Lp1done
	movsd	(%rdx,%rax,8), %xmm6
	movsd	(%r8,%rax,8), %xmm7
	vbroadcastsd	%xmm6, %ymm6
	vbroadcastsd	%xmm7, %ymm7
	movq	%rax, %r14
	imulq	%rdi, %r14
	movq	$0, %rbx
.Lp1j:
	cmpq	%rdi, %rbx
	je	.Lp1jdone
	movq	%rbx, %r15
	addq	$8, %r15
	cmpq	%rdi, %r15
	jge	.Lp1v
	cmpq	%rdi, %rbx
	je	.Lp1jdone
	movsd	(%rcx,%rbx,8), %xmm8
	movsd	(%r9,%rbx,8), %xmm9
	mulsd	%xmm6, %xmm8
	mulsd	%xmm7, %xmm9
	addsd	%xmm9, %xmm8
	addsd	%xmm8, 8(%rsi,%r14)
	incq	%rbx
	jmp	.Lp1j
.Lp1v:
	vmovupd	(%rcx,%rbx,8), %ymm8
	vmovupd	(%r9,%rbx,8), %ymm9
	vmulpd	%ymm6, %ymm8, %ymm10
	vmulpd	%ymm7, %ymm9, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm12
	vmovupd	8(%rsi,%r14,%rbx,8), %ymm13
	vaddpd	%ymm12, %ymm13, %ymm14
	vmovupd	%ymm14, 8(%rsi,%r14,%rbx,8)
	addq	$8, %rbx
	jmp	.Lp1j
.Lp1jdone:
	incq	%rax
	jmp	.Lp1i
.Lp1done:

	# Phase 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
	movsd	72(%rsp), %xmm2
	movq	$0, %rax
.Lp2i:
	cmpq	%rdi, %rax
	je	.Lp2done
	vxorpd	%xmm3, %xmm3
	movq	$0, %rbx
	movq	%rax, %r14
.Lp2j:
	cmpq	%rdi, %rbx
	je	.Lp2jdone
	movq	%rbx, %rax
	imulq	%rdi, %rax
	addq	%r14, %rax
	movsd	8(%rsi,%rax), %xmm8
	movsd	(%r12,%rbx,8), %xmm9
	mulsd	%xmm9, %xmm8
	addsd	%xmm8, %xmm3
	incq	%rbx
	jmp	.Lp2j
.Lp2jdone:
	mulsd	%xmm2, %xmm3
	movsd	8(%r11,%r14), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, 8(%r11,%r14)
	incq	%rax
	jmp	.Lp2i
.Lp2done:

	# Phase 3: x[i] += z[i]
	movq	$0, %rax
.Lp3:
	cmpq	%rdi, %rax
	je	.Lp3done
	movq	%rax, %r15
	addq	$8, %r15
	cmpq	%rdi, %r15
	jge	.Lp3v
	movsd	(%r13,%rax,8), %xmm3
	movsd	(%r11,%rax,8), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.Lp3
.Lp3v:
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$8, %rax
	jmp	.Lp3
.Lp3done:

	# Phase 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
	movsd	64(%rsp), %xmm2
	movq	$0, %rax
.Lp4i:
	cmpq	%rdi, %rax
	je	.Lp4done
	vxorpd	%xmm3, %xmm3
	movq	$0, %rbx
	movq	%rax, %r14
	imulq	%rdi, %r14
.Lp4j:
	cmpq	%rdi, %rbx
	je	.Lp4jdone
	movq	%rbx, %r15
	addq	$8, %r15
	cmpq	%rdi, %r15
	jge	.Lp4v
	movsd	8(%rsi,%r14,%rbx,8), %xmm8
	movsd	(%r11,%rbx,8), %xmm9
	mulsd	%xmm9, %xmm8
	addsd	%xmm8, %xmm3
	incq	%rbx
	jmp	.Lp4j
.Lp4v:
	vmovupd	8(%rsi,%r14,%rbx,8), %ymm8
	vmovupd	(%r11,%rbx,8), %ymm9
	vfmadd231pd	%ymm8, %ymm9, %ymm3
	addq	$8, %rbx
	jmp	.Lp4j
.Lp4jdone:
	mulsd	%xmm2, %xmm3
	movsd	8(%r10,%rax), %xmm4
	addsd	%xmm3, %xmm4
	movsd	%xmm4, 8(%r10,%rax)
	incq	%rax
	jmp	.Lp4i
.Lp4done:

	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
