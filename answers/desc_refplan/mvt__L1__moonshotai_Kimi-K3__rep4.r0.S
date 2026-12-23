	.text
	.p2align	4
	.globl	mvt
	.type	mvt, @function
mvt:
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	# r10 = i (row), r11 = j (column), rax = n & -4
	movq	%rdi, %rax
	andq	$-4, %rax
	xorl	%r10d, %r10d
	testq	%rdi, %rdi
	jle	.Ldone
	.p2align	4
.Lrow:
	# ymm2: dot-product accumulator for row i; ymm3: y_2[i] in all lanes
	vxorpd	%ymm2, %ymm2, %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3
	xorl	%r11d, %r11d
	.p2align	4
.Lvec:					# vector part: j = 0 .. (n & -4), step 4
	cmpq	%rax, %r11
	jge	.Lvecend
	vmovupd	(%r9,%r11,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5		# y_1[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2		# acc += A[i][j..] * y_1[j..]
	vmulpd	%ymm3, %ymm4, %ymm5		# A[i][j..] * y_2[i]
	vmovupd	(%rdx,%r11,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r11,8)		# x2[j..] += A[i][j..] * y_2[i]
	addq	$4, %r11
	jmp	.Lvec
.Lvecend:
	# reduce ymm2 to a scalar in xmm0
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm0		# xmm0[0] = sum of all 4 lanes
	.p2align	4
.Lsc:					# scalar tail: j = (n & -4) .. n
	cmpq	%rdi, %r11
	jge	.Lscend
	vmovsd	(%r9,%r11,8), %xmm4		# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0		# acc += A[i][j] * y_1[j]
	vmulsd	%xmm3, %xmm4, %xmm5		# A[i][j] * y_2[i]
	vmovsd	(%rdx,%r11,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%r11,8)		# x2[j] += A[i][j] * y_2[i]
	addq	$1, %r11
	jmp	.Lsc
.Lscend:
	vmovsd	(%rsi,%r10,8), %xmm4
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)		# x1[i] += row dot product
	leaq	(%r9,%rdi,8), %r9		# advance to next row of A
	addq	$1, %r10
	cmpq	%rdi, %r10
	jl	.Lrow
.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
