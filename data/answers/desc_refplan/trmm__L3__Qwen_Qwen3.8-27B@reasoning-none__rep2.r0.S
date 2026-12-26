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

	# ymm0 = broadcast alpha (xmm0 low lane stays alpha)
	vbroadcastsd	%xmm0, %ymm0

	# i = 0
	movq	$0, %r9
.Lrow_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	# r8 = B + 8*n*i
	movq	%rbx, %r8
	imulq	%r9, %r8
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
	addq	%rcx, %r10

	# rax = A + 8*(k*m + i)
	movq	%rdi, %rax
	imulq	%r11, %rax
	movq	%r9, %rcx
	sall	$3, %rcx
	addq	%rax, %rcx
	addq	%rdx, %rcx
	# Now rcx = A[k][i]

	# Load A[k][i] and broadcast to ymm2
	vmovsd	(%rcx), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Vector part: j = 0 to r12 step 4
	# Use separate multiplies to avoid data hazards
	movq	%r12, %rax
	cmpq	$0, %rax
	je	.Lscale_scalar
.Lvec_loop:
	vmovupd	16*8*(%r8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, 16*8*(%r8)
	addq	$16*8, %r8
	subq	$4, %rax
	cmpq	$0, %rax
	jne	.Lvec_loop

	# Advance r8 back to start of row i
	# Actually r8 has been advanced, we need to reset for scalar part
	# Let me reconsider the approach

.Lscale:
	# Scale row i by alpha
	# Vector part
	movq	%r12, %rax
	cmpq	$0, %rax
	je	.Lscale_scalar
	movq	%rbx, %r8
	imulq	%r9, %r8
	addq	%rcx, %r8
.Lvec_scale:
	vmovupd	16*8*(%r8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, 16*8*(%r8)
	addq	$16*8, %r8
	subq	$4, %rax
	cmpq	$0, %rax
	jne	.Lvec_scale

.Lscale_scalar:
	# Scalar tail for scaling
	movq	%rbx, %r8
	imulq	%r9, %r8
	addq	%rcx, %r8
	# But we already did vector part up to r12
	# Start scalar from r12
	movq	%r12, %rax
.Lscalar_scale:
	cmpq	%rbx, %rax
	jge	.Lnext_row
	vmovsd	8*(%r8, %rax), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 8*(%r8, %rax)
	addq	$1, %rax
	jmp	.Lscalar_scale

.Lnext_row:
	# Advance to next row i
	addq	$1, %r9
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
