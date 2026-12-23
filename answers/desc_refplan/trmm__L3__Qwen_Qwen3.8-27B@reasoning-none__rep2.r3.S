	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12

	# rbx = n
	movq	%rsi, %rbx
	# r12 = n & -4
	andq	$-4, %rbx
	movq	%rbx, %r12

	# ymm0 = broadcast alpha
	vbroadcastsd	%xmm0, %ymm0

	# i = 0
	movq	$0, %r9
.Lrow_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	# r8 = B + 8*n*i
	movq	%rbx, %r8
	imulq	%r9, %r8
	sall	$3, %r8
	addq	%rcx, %r8

	# Inner loop over k from i+1 to m-1
	movq	%r9, %r11
	addq	$1, %r11
.Lk_loop:
	cmpq	%rdi, %r11
	jge	.Lscale

	# r10 = B + 8*n*k
	movq	%rbx, %r10
	imulq	%r11, %r10
	sall	$3, %r10
	addq	%rcx, %r10

	# r14 = A + 8*(k*m + i)
	movq	%rdi, %rax
	imulq	%r11, %rax
	sall	$3, %rax
	movq	%r9, %r14
	sall	$3, %r14
	addq	%rax, %r14
	addq	%rdx, %r14

	# Load A[k][i] and broadcast to ymm2
	vmovsd	(%r14), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Vector part: j = 0 to r12 step 4
	# r13 = base of row i (same as r8)
	movq	%r8, %r13
	# r15 = j counter
	movq	$0, %r15
	vxorpd	%ymm4, %ymm4
.Lvec_loop:
	cmpq	%r12, %r15
	jge	.Lk_scale_tail
	vmovupd	128*(%r13, %r15), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, 128*(%r13, %r15)
	addq	$4, %r15
	jmp	.Lvec_loop

.Lk_scale_tail:
	# Scalar tail: j from r12 to n-1
	movq	%r12, %r15
	vxorpd	%xmm4, %xmm4
.Lscalar_k:
	cmpq	%rbx, %r15
	jge	.Lnext_k
	vmovsd	8*(%r13, %r15), %xmm3
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, 8*(%r13, %r15)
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
	vmovupd	128*(%r8, %r15), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, 128*(%r8, %r15)
	addq	$4, %r15
	jmp	.Lvec_scale

.Lscale_scalar:
	movq	%r12, %r15
.Lscalar_scale:
	cmpq	%rbx, %r15
	jge	.Lnext_row
	vmovsd	8*(%r8, %r15), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 8*(%r8, %r15)
	addq	$1, %r15
	jmp	.Lscalar_scale

.Lnext_row:
	addq	$1, %r9
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
