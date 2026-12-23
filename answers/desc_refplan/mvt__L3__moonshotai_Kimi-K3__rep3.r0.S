	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (row ptr)
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d			# i = 0
.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2		# dot-product accumulator for x1[i]
	vbroadcastsd (%r8,%r10,8), %ymm3	# ymm3 = y_2[i] in all lanes
	xorl	%r11d, %r11d			# j = 0
.Lvec:
	cmpq	%rax, %r11
	jge	.Lvecend
	vmovupd	(%r9,%r11,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5		# y_1[j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2		# acc += A[i][j..] * y_1[j..]
	vmulpd	%ymm3, %ymm4, %ymm4		# A[i][j..] * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm4, %ymm4	# += x2[j..]
	vmovupd	%ymm4, (%rdx,%r11,8)
	addq	$4, %r11
	jmp	.Lvec
.Lvecend:
	# reduce ymm2 horizontally into xmm2[0]
	vextractf128 $1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	# scalar tail: j from n&-4 to n-1 (r11 already == n&-4)
.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lscalend
	vmovsd	(%r9,%r11,8), %xmm4		# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2		# acc += A[i][j] * y_1[j]
	vmulsd	%xmm3, %xmm4, %xmm4		# A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4	# += x2[j]
	vmovsd	%xmm4, (%rdx,%r11,8)
	incq	%r11
	jmp	.Lscalar
.Lscalend:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2	# x1[i] += acc
	vmovsd	%xmm2, (%rsi,%r10,8)
	leaq	(%r9,%rdi,8), %r9		# advance A to next row
	incq	%r10
	jmp	.Lrow
.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
