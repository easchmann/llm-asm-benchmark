	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Register use:
#   rax  = 8*n (row stride in bytes)
#   rsi  = pointer to current row of L (advanced by 8*n per row)
#   r8   = i (row index)
#   r9   = j (column index)
#   r10  = i + 1 (number of used entries in the row)
#   r11  = (i + 1) & -4 (vector-part bound)
#   ymm0 = 4-lane partial sums, ymm1 = temporary
# Only caller-saved registers are used; nothing is saved/restored.

trmv:
	movq	%rdi, %rax
	shlq	$3, %rax		# rax = 8*n
	xorl	%r8d, %r8d		# i = 0

.Lrow_loop:
	cmpq	%rdi, %r8
	jge	.Ldone

	leaq	1(%r8), %r10		# r10 = i + 1
	movq	%r10, %r11
	andq	$-4, %r11		# r11 = (i + 1) & -4

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorl	%r9d, %r9d		# j = 0

# Vector part: 4 columns at a time, j < r11 (r11 <= i+1, never past the diagonal)
.Lvec_loop:
	cmpq	%r11, %r9
	jge	.Lvec_done
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	jmp	.Lvec_loop
.Lvec_done:

# Reduce ymm0 to a scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

# Scalar part: remaining columns j < i + 1
.Lscalar_loop:
	cmpq	%r10, %r9
	jge	.Lstore
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar_loop
.Lstore:

	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	addq	%rax, %rsi		# next row of L
	incq	%r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
