	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function

cross_accumulate:
	# rdi = b, rsi = v, rdx = n, rcx = current column of K
	# r8  = u, r9  = c
	xorl	%r10d, %r10d                  # r10 = column index j

.Lcolumn_loop:
	vbroadcastsd	(%rdi,%r10,8), %ymm0   # ymm0 = b[j] in every lane
	xorl	%r11d, %r11d                  # r11 = row index i
	vxorpd	%ymm1, %ymm1, %ymm1           # vector dot-product accumulator

.Lvector_loop:
	leaq	4(%r11), %rax
	cmpq	%rdx, %rax
	jg	.Lreduce_dot

	vmovupd	(%rcx,%r11,8), %ymm2          # four elements of K[:,j]

	# u[i:i+4] += K[i:i+4,j] * b[j]
	vmulpd	%ymm0, %ymm2, %ymm3
	vaddpd	(%r8,%r11,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r11,8)

	# Accumulate K[i:i+4,j] * c[i:i+4] for v[j].
	vmulpd	(%r9,%r11,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	addq	$4, %r11
	jmp	.Lvector_loop

.Lreduce_dot:
	# Horizontally sum the four lanes of ymm1 into xmm1.
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

.Lscalar_loop:
	cmpq	%rdx, %r11
	jge	.Lfinish_column

	vmovsd	(%rcx,%r11,8), %xmm2          # K[i,j]

	# u[i] += K[i,j] * b[j]
	vmulsd	%xmm0, %xmm2, %xmm3
	vaddsd	(%r8,%r11,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r11,8)

	# Accumulate K[i,j] * c[i].
	vmulsd	(%r9,%r11,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	incq	%r11
	jmp	.Lscalar_loop

.Lfinish_column:
	vaddsd	(%rsi,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%r10,8)          # v[j] += K[:,j] dot c

	leaq	(%rcx,%rdx,8), %rcx            # advance to the next K column
	incq	%r10
	cmpq	%rdx, %r10
	jl	.Lcolumn_loop

	vzeroupper
	ret

	.size	cross_accumulate, .-cross_accumulate
	.section	.note.GNU-stack,"",@progbits
