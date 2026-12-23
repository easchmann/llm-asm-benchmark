	.file	"trmv.S"
	.globl	trmv
	.type	trmv, @function
trmv:
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%r9
	push	%r8

	# rdi = n, rsi = L, rdx = x, rcx = y
	mov	%rdi, %r15		# r15 = n
	mov	%rsi, %r14		# r14 = L
	mov	%rdx, %r13		# r13 = x
	mov	%rcx, %r12		# r12 = y
	mov	$0, %r8		# r8 = i (row index)

.Lrow_loop:
	cmp	%r15, %r8
	jge	.Lend

	# r10 = i + 1
	leaq	1(%r8), %r10

	# Number of 4-groups in the vector part
	mov	%r10, %r11
	shr	$2, %r11		# r11 = (i+1) >> 2

	# Accumulator
	vpxor	%ymm0, %ymm0, %ymm0

	# r9 = pointer to L[i][0]
	mov	%r14, %r9
	imul	%r15, %r8		# r8 = i * n ... but I need i later!
	# Let me save i
	mov	%r8, %rax		# wait, r8 is still i at this point
	# No, I just did imul which destroyed r8. Let me be careful.
	
	# Restart: compute L_row pointer properly
	# L_row = L + i * n * 8
	mov	%r8, %rax		# rax = i
	mov	%r15, %rcx
	imul	%rax, %rcx		# rcx = i * n
	shlq	$3, %rcx		# rcx = i * n * 8
	leaq	(%r14, %rcx, 1), %r9	# r9 = L + i*n*8 = L_row
	
	# Vector loop
	mov	%r13, %r10		# r10 = x pointer (will advance)
.Lvec_loop:
	test	%r11, %r11
	jle	.Lvec_done
	vmovupd	(%r9), %ymm2
	vmulpd	(%r10), %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	$32, %r9
	addq	$32, %r10
	decq	%r11
	jmp	.Lvec_loop
.Lvec_done:

	# Horizontal reduction of ymm0
	vextractf128	$1, %ymm0, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm1
	vextractf64x1	$1, %ymm1, %xmm1
	vmovlpd	%ymm1, %xmm0
	vaddpd	%xmm0, %xmm1, %xmm0
	# xmm0 now has the sum of the vector part

	# Scalar part: columns from scalar_start to i
	# scalar_start = ((i+1) >> 2) << 2
	mov	%r8, %r9		# r9 = i
	leaq	1(%r9), %r9		# r9 = i+1
	shr	$2, %r9
	shl	$2, %r9		# r9 = scalar_start (column index)

	# x_ptr = x + scalar_start * 8
	mov	%r13, %r10
	shlq	$3, %r9		# r9 = scalar_start * 8
	leaq	(%r10, %r9, 1), %r10	# r10 = x + scalar_start*8

	# L_ptr = L_row + scalar_start * 8
	# L_row was computed as r14 + i*n*8, but I overwrote things. Recompute:
	mov	%r8, %rax
	mov	%r15, %rcx
	imul	%rax, %rcx
	shlq	$3, %rcx
	leaq	(%r14, %rcx, 1), %r11	# r11 = L_row
	mov	%r8, %r9
	leaq	1(%r9), %r9
	shr	$2, %r9
	shl	$2, %r9		# r9 = scalar_start
	shlq	$3, %r9
	leaq	(%r11, %r9, 1), %r11	# r11 = L_row + scalar_start*8

	# Scalar loop: j = scalar_start to i
	# Compare: we need scalar_start <= i
	# r9 currently holds scalar_start*8, let me use a counter
	mov	%r8, %r9		# r9 = i (upper bound for j)
.Lscalar_loop:
	cmpq	%r8, %r9		# if j > i, done... wait, I need j as counter
	# Let me use: j starts at scalar_start, ends at i
	# I'll store scalar_start in r10... no, r10 is x_ptr.
	# Let me use a different approach: iterate with a counter
	
	# Actually, let me just compare the column index. I'll restructure:
	# Use r11 for L_ptr, r10 for x_ptr, and a counter in r9
	# But r9 got reused. Let me just do:
	
	# The number of scalar elements = i - scalar_start + 1
	# Let me compute that and loop.
	mov	%r8, %rax		# rax = i
	leaq	1(%r8), %rax		# rax = i+1
	shr	$2, %rax
	shl	$2, %rax		# rax = scalar_start
	mov	%r8, %rcx
	subq	%rax, %rcx		# rcx = i - scalar_start
	addq	$1, %rcx		# rcx = i - scalar_start + 1 = number of scalar elements
	# But r10 and r11 are already set up. Let me just check if rcx > 0
.Lscalar_loop2:
	test	%rcx, %rcx
	jle	.Lscalar_done
	vmovlpd	(%r11), %xmm2
	vmulsd	(%r10), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %r10
	addq	$8, %r11
	decq	%rcx
	jmp	.Lscalar_loop2
.Lscalar_done:

	# Store result: y[i] = xmm0
	mov	%r8, %rax
	shlq	$3, %rax
	leaq	(%r12, %rax, 1), %rax
	vmovsd	%xmm0, (%rax)

	# Next row
	incq	%r8
	jmp	.Lrow_loop

.Lend:
	vzeroupper
	pop	%r8
	pop	%r9
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	ret
	.size	trmv, .-trmv
