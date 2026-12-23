	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# rdi = n, rsi = L (advanced row by row), rdx = x, rcx = y
	# r8 = i, r9 = j, r10 = i+1, r11 = (i+1) & -4
	xor	%r8d, %r8d		# i = 0
row_loop:
	cmp	%rdi, %r8
	jge	done

	lea	1(%r8), %r10		# r10 = i + 1 (entries used in this row)
	mov	%r10, %r11
	and	$-4, %r11		# r11 = (i+1) rounded down to multiple of 4

	vxorpd	%ymm0, %ymm0, %ymm0	# 4-lane accumulator
	xor	%r9d, %r9d		# j = 0

vec_loop:
	cmp	%r11, %r9
	jge	reduce
	vmovupd	(%rsi,%r9,8), %ymm1	# L[i][j..j+3]
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r9
	jmp	vec_loop

reduce:
	# horizontal sum of ymm0 into low double of xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

scalar_loop:
	cmp	%r10, %r9		# while j <= i
	jge	store
	vmovsd	(%rsi,%r9,8), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r9
	jmp	scalar_loop

store:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	lea	(%rsi,%rdi,8), %rsi	# advance L to next row
	inc	%r8
	jmp	row_loop

done:
	vzeroupper
	ret
	.size	trmv, .-trmv
