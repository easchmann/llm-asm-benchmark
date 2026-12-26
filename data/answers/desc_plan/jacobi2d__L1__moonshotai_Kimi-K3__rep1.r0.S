	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# System V args:	rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Strategy: run 2*tsteps identical stencil passes, swapping the src/dst
# pointers after each pass (A->B, B->A, A->B, ...). 2*tsteps is even, so the
# final pass writes A, matching the C reference exactly.
#
# Register use:
#   rdi = pass counter (2*tsteps)	rsi = n
#   rdx = current src base		rcx = current dst base
#   r8  = row stride in bytes (8*n)	rax = j (column index)
#   r9  = &src[i-1][0]			r10 = &src[i][0]
#   r11 = &src[i+1][0]			rbx = &dst[i][0]
#   r12 = remaining interior rows	r13 = column bound scratch
#   ymm12 = {0.2, 0.2, 0.2, 0.2}

jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	leaq	(%rdi,%rdi), %rdi		# pass count = 2 * tsteps
	leaq	(,%rsi,8), %r8			# row stride = 8*n bytes
	vbroadcastsd .LC0(%rip), %ymm12		# broadcast 0.2 into all lanes

	testq	%rdi, %rdi
	jle	.Ldone				# (tsteps >= 1 by contract)

# ---------------- outer loop over passes ----------------
.Lpass_loop:
	# initialize row pointers for the first interior row (i = 1)
	movq	%rdx, %r9			# &src[0][0]  (row i-1)
	leaq	(%rdx,%r8), %r10		# &src[1][0]  (row i)
	leaq	(%r10,%r8), %r11		# &src[2][0]  (row i+1)
	leaq	(%rcx,%r8), %rbx		# &dst[1][0]  (row i)
	leaq	-2(%rsi), %r12			# n-2 interior rows
	testq	%r12, %r12
	jle	.Lpass_end			# nothing to write if n <= 2

# ---------------- loop over interior rows ----------------
.Lrow_loop:
	movl	$1, %eax			# j = 1 (first interior column)
	leaq	-5(%rsi), %r13			# last j with j+3 <= n-2
	cmpq	%r13, %rax
	jg	.Lrow_tail			# no full 4-wide vector fits

# 4 doubles per iteration; unaligned loads/stores (j starts at 1).
# Addition order matches the C expression: center, left, right, down, up.
.Lvec_loop:
	vmovupd	(%r10,%rax,8), %ymm0		# src[i][j..j+3]     (center)
	vaddpd	-8(%r10,%rax,8), %ymm0, %ymm0	# + src[i][j-1..j+2] (left)
	vaddpd	8(%r10,%rax,8), %ymm0, %ymm0	# + src[i][j+1..j+4] (right)
	vaddpd	(%r11,%rax,8), %ymm0, %ymm0	# + src[i+1][j..j+3] (down)
	vaddpd	(%r9,%rax,8), %ymm0, %ymm0	# + src[i-1][j..j+3] (up)
	vmulpd	%ymm12, %ymm0, %ymm0		# * 0.2
	vmovupd	%ymm0, (%rbx,%rax,8)		# dst[i][j..j+3]
	addq	$4, %rax
	cmpq	%r13, %rax
	jle	.Lvec_loop

.Lrow_tail:
	leaq	-2(%rsi), %r13			# n-2 = last interior column
	cmpq	%r13, %rax
	jg	.Lrow_next			# row already complete
	cmpq	$6, %rsi
	jl	.Lscalar_loop			# n in {3,4,5}: scalar fallback

	# n >= 6 with 1..3 leftover columns: one final unaligned vector at
	# j = n-5 covers columns n-5..n-2. The 1..3 overlap columns are
	# recomputed bit-identically (src is never written during a pass).
	leaq	-5(%rsi), %rax
	vmovupd	(%r10,%rax,8), %ymm0
	vaddpd	-8(%r10,%rax,8), %ymm0, %ymm0
	vaddpd	8(%r10,%rax,8), %ymm0, %ymm0
	vaddpd	(%r11,%rax,8), %ymm0, %ymm0
	vaddpd	(%r9,%rax,8), %ymm0, %ymm0
	vmulpd	%ymm12, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rax,8)
	jmp	.Lrow_next

# scalar loop for tiny n (interior width 1..3); VEX scalar forms
.Lscalar_loop:
	vmovsd	(%r10,%rax,8), %xmm0
	vaddsd	-8(%r10,%rax,8), %xmm0, %xmm0
	vaddsd	8(%r10,%rax,8), %xmm0, %xmm0
	vaddsd	(%r11,%rax,8), %xmm0, %xmm0
	vaddsd	(%r9,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0		# low lane of xmm12 is 0.2
	vmovsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	cmpq	%r13, %rax
	jle	.Lscalar_loop

.Lrow_next:
	addq	%r8, %r9
	addq	%r8, %r10
	addq	%r8, %r11
	addq	%r8, %rbx
	decq	%r12
	jnz	.Lrow_loop

.Lpass_end:
	xchgq	%rdx, %rcx			# swap src <-> dst
	decq	%rdi
	jnz	.Lpass_loop

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
