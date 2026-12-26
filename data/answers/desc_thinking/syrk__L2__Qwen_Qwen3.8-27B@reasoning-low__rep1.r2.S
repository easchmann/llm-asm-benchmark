	.file	"syrk.s"
	.text
	.globl	syrk
	.type	syrk, @function

syrk:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	# Arguments: %rdi=n, %rsi=m, %xmm0=alpha, %xmm1=beta, %r8=C, %r9=A
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%r8, %r14
	movq	%r9, %r15
	movsd	%xmm0, (%rsp)
	movsd	%xmm1, 8(%rsp)

	xorl	%ebx, %ebx

.Louter:
	cmpq	%r12, %rbx
	jge	.Ldone

	# r8 = &A[i][0] = A + i*m*8
	movq	%rbx, %r8
	imulq	%r13, %r8
	shlq	$3, %r8
	addq	%r15, %r8

	xorl	%r11d, %r11d

.Linner:
	cmpq	%rbx, %r11
	jg	.Lnext_i

	# r9 = &A[j][0] = A + j*m*8
	movq	%r11, %r9
	imulq	%r13, %r9
	shlq	$3, %r9
	addq	%r15, %r9

	# rax = &C[i][j] = C + (i*n + j)*8
	movq	%rbx, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	shlq	$3, %rax
	addq	%r14, %rax

	# Dot product: A[i] (r8) dot A[j] (r9), length m (r13)
	# Use r10 as running pointer for A[i], r9 for A[j]
	movq	%r8, %r10

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%xmm1, %xmm1, %xmm1

	# Vector loop: 4 doubles per iteration
	movq	%r13, %rcx
	shrq	$2, %rcx

.Lvloop:
	testq	%rcx, %rcx
	jz	.Lvloop_done
	vmovupd	(%r10), %ymm2
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %r10
	addq	$32, %r9
	decq	%rcx
	jmp	.Lvloop

.Lvloop_done:
	# Scalar tail: m % 4 remaining elements
	movq	%r13, %rcx
	andl	$3, %ecx

.Ltail:
	testq	%rcx, %rcx
	jz	.Ltail_done
	vmovsd	(%r10), %xmm2
	vmulsd	(%r9), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %r10
	addq	$8, %r9
	decq	%rcx
	jmp	.Ltail

.Ltail_done:
	# Reduce ymm0 = [d0, d1, d2, d3] to scalar
	vextractf128	$1, %ymm0, %xmm4
	vextractf128	$0, %ymm0, %xmm5
	vaddpd	%xmm4, %xmm5, %xmm5	# xmm5 = [d0+d2, d1+d3]
	movhlps	%xmm5, %xmm4		# xmm4[0] = d1+d3 (SSE2)
	addsd	%xmm4, %xmm5		# xmm5[0] = d0+d1+d2+d3
	vaddsd	%xmm1, %xmm5, %xmm5	# add scalar tail

	# C[i][j] = alpha * dot + beta * C[i][j]
	movsd	(%rsp), %xmm1
	movsd	8(%rsp), %xmm2
	movsd	(%rax), %xmm3
	vmulsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	movsd	%xmm1, (%rax)

	incl	%r11d
	jmp	.Linner

.Lnext_i:
	incl	%ebx
	jmp	.Louter

.Ldone:
	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
