/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * System V AMD64:
 *   %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (lower-triangular matrix-vector product)
 *
 * Register use (all caller-saved, no stack frame needed):
 *   %rdi  n (unchanged)             %rax  m = i+1 (row length)
 *   %rsi  jend = m & -4 (L base register reused after rowPtr is set up)
 *   %rdx  x (unchanged)             %r8   i       (outer index)
 *   %rcx  y (unchanged)             %r9   rowPtr  (byte address of L[i*n])
 *   %r10  j (inner index, elements) %r11  row stride in bytes = 8*n
 *   %ymm0 vector accumulator, later %xmm0 scalar sum
 *   %ymm1 / %xmm1 scratch
 *
 * AVX (256-bit, 4 doubles/vector). No FMA (not guaranteed by AVX2).
 * Unaligned loads throughout; never reads columns > i (upper triangle),
 * never reads x beyond index i, writes each y[i] exactly once.
 * Leaf function: makes no calls, touches no callee-saved registers.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	movq	%rsi, %r9		# rowPtr = L
	movq	%rdi, %r11
	shlq	$3, %r11		# row stride = 8*n bytes
	xorl	%r8d, %r8d		# i = 0
	testq	%rdi, %rdi
	jle	.Ldone			# entry guard (n >= 1 per contract)

.Louter:
	leaq	1(%r8), %rax		# m = i + 1  (elements this row, >= 1)
	movq	%rax, %rsi
	andq	$-4, %rsi		# jend = m & -4 (multiple of 4 <= m)

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = {0,0,0,0}
	xorl	%r10d, %r10d		# j = 0

	cmpq	%rsi, %r10		# vector part runs floor((i+1)/4) times
	jge	.Lreduce

.Lvec:					# 4 doubles per iteration, columns j..j+3 <= i
	vmovupd	(%r9,%r10,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	cmpq	%rsi, %r10
	jl	.Lvec

.Lreduce:				# horizontal sum of %ymm0 -> %xmm0 (runs even if
	vextractf128 $1, %ymm0, %xmm1	#  the vector loop never ran: acc is zero then)
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1.lo = xmm0.hi
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpq	%rax, %r10		# scalar tail: (i+1) % 4 iterations (0..3)
	jge	.Lstore

.Ltail:
	vmovsd	(%r9,%r10,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	cmpq	%rax, %r10
	jl	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	addq	%r11, %r9		# rowPtr += 8*n (next row)
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Louter

.Ldone:
	vzeroupper			# we dirtied ymm0/ymm1
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
