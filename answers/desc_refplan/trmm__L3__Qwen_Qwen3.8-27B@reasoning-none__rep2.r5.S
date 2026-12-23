	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rbx = n
	movq	%rsi, %rbx
	# r12 = n & -4
	movq	%rbx, %r12
	andq	$-4, %r12

	# ymm0 = broadcast alpha
	vbroadcastsd	%xmm0, %ymm0

	# i = 0
	movq	$0, %r9
.Lrow_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	# r13 = B + 8*n*i
	movq	%rbx, %r14
	imulq	%r9, %r14
	sall	$3, %r14
	addq	%rcx, %r14
	movq	%r14, %r13

	# Inner loop over k from i+1 to m-1
	movq	%r9, %r11
	addq	$1, %r11
.Lk_loop:
	cmpq	%rdi, %r11
	jge	.Lscale

	# r10 = B + 8*n*k (use r14 temporarily)
	movq	%rbx, %r14
	imulq	%r11, %r14
	sall	$3, %r14
	addq	%rcx, %r14

	# r15 = A + 8*(k*m + i)
	movq	%rdi, %rax
	imulq	%r11, %rax
	sall	$3, %rax
	movq	%r9, %rcx
	sall	$3, %rcx
	addq	%rax, %rcx
	addq	%rdx, %rcx
	movq	%rcx, %r15

	# Load A[k][i] and broadcast to ymm2
	vmovsd	(%r15), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Vector part: j = 0 to r12 step 4
	# r13 already holds base of row i (B row i)
	movq	$0, %r15
	vxorpd	%ymm4, %ymm4
.Lvec_loop:
	cmpq	%r12, %r15
	jge	.Lk_scale_tail
	vmovupd	0(%r13, %r15, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, 0(%r13, %r15, 8)
	addq	$4, %r15
	jmp	.Lvec_loop

.Lk_scale_tail:
	# Scalar tail: j from r12 to n-1
	movq	%r12, %r15
	vxorpd	%xmm4, %xmm4
.Lscalar_k:
	cmpq	%rbx, %r15
	jge	.Lnext_k
	vmovsd	0(%r13, %r15, 8), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, 0(%r13, %r15, 8)
	addq	$1, %r15
	jmp	.Lscalar_k

.Lnext_k:
	addq	$1, %r11
	jmp	.Lk_loop

.Lscale:
	# Scale row i by alpha
	# Vector part
	movq	$0, %r15
.Lvec_scale:
	cmpq	%r12, %r15
	jge	.Lscale_scalar
	vmovupd	0(%r13, %r15, 8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, 0(%r13, %r15, 8)
	addq	$4, %r15
	jmp	.Lvec_scale

.Lscale_scalar:
	movq	%r12, %r15
.Lscalar_scale:
	cmpq	%rbx, %r15
	jge	.Lnext_row
	vmovsd	0(%r13, %r15, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 0(%r13, %r15, 8)
	addq	$1, %r15
	jmp	.Lscalar_scale

.Lnext_row:
	addq	$1, %r9
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
