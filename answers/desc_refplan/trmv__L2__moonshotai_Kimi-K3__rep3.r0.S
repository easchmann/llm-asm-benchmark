	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#   r8  = i (row index)
#   r9  = j (column index)
#   r10 = i + 1 (number of valid entries in row i)
#   r11 = (i + 1) & -4 (vectorized column count)
#   rsi advances to the current row of L as i increases.
#   ymm0 = four-lane accumulator, ymm1 = temporary.

trmv:
	xor	%r8d, %r8d		# i = 0

row_loop:
	cmp	%rdi, %r8
	jge	done			# while (i < n)

	lea	1(%r8), %r10		# r10 = i + 1
	mov	%r10, %r11
	and	$-4, %r11		# r11 = (i + 1) rounded down to a multiple of 4

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xor	%r9d, %r9d		# j = 0

vec_loop:
	cmp	%r11, %r9
	jge	vec_done		# while (j < r11)
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r9
	jmp	vec_loop

vec_done:
	# horizontal sum of the 4 lanes of ymm0 into xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

scalar_loop:
	cmp	%r10, %r9
	jge	scalar_done		# while (j <= i)
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r9
	jmp	scalar_loop

scalar_done:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	lea	(%rsi,%rdi,8), %rsi	# advance to next row of L (8*n bytes)
	inc	%r8
	jmp	row_loop

done:
	vzeroupper
	ret

	.size	trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
