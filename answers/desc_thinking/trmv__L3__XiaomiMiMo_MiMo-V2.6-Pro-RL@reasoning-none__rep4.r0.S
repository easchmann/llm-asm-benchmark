	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# Arguments:
	#   rdi = n
	#   rsi = L
	#   rdx = x
	#   rcx = y

	# Compute n*n for end-pointer of L
	mov	%rdi,%r8			# r8 = n
	imul	%rdi,%r8			# r8 = n*n
	lea	(%rsi,%r8,8),%r9		# r9 = end of L (L + n*n*8)

	mov	$8,%r10				# r10 = active bytes of current row = (i+1)*8

	.p2align 5
.Louter:
	# For row i, valid entries are columns 0..i, i.e. (i+1) doubles.
	# The diagonal entry of row i is L[i][i] = x[i] * L[i][i] must be included.
	# Our loop below sums j=0..i inclusive.

	xorpd	%xmm0,%xmm0			# acc = 0
	mov	%rsi,%r11			# r11 = current L pointer
	mov	%rdx,%r12			# r12 = current x pointer
	lea	(%rsi,%r10),%r13		# r13 = end of active segment of this row

	.p2align 4
.Linner:
	movsd	(%r11),%xmm1			# L[i][j]
	mulsd	(%r12),%xmm1			# * x[j]
	addsd	%xmm1,%xmm0
	add	$8,%r11
	add	$8,%r12
	cmp	%r13,%r11
	jb	.Linner

	movsd	%xmm0,(%rcx)			# y[i] = sum
	add	$8,%rcx				# y++
	lea	(%rsi,%r8,8),%rsi		# rsi += n*8  -> next row
	add	$8,%r10				# active segment grows by 8
	cmp	%r9,%rsi
	jb	.Louter

	ret

	.size	trmv, .-trmv
