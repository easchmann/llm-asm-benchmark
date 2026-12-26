	.text
	.globl	mvt
	.type	mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (vector loop bound)
	xorl	%r10d, %r10d			# i = 0

.Lrow:
	cmpq	%rdi, %r10
	jge	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2		# dot accumulator = 0
	vbroadcastsd (%r8,%r10,8), %ymm3	# ymm3 = y_2[i] broadcast
	xorl	%r11d, %r11d			# j = 0

.Lvec:
	cmpq	%rax, %r11
	jge	.Lvecdone
	vmovupd	(%r9,%r11,8), %ymm4		# ymm4 = A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5		# ymm5 = y_1[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2		# dot += A[i][j..] * y_1[j..]
	vmovupd	(%rdx,%r11,8), %ymm5		# ymm5 = x2[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5		# x2[..] += A[i][j..] * y_2[i]
	vmovupd	%ymm5, (%rdx,%r11,8)
	addq	$4, %r11
	jmp	.Lvec

.Lvecdone:
	vextractf128 $1, %ymm2, %xmm4		# reduce 4 lanes to scalar
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

.Lscalar:
	cmpq	%rdi, %r11
	jge	.Lscalardone
	vmovsd	(%r9,%r11,8), %xmm4		# xmm4 = A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2		# dot += A[i][j] * y_1[j]
	vmovsd	(%rdx,%r11,8), %xmm5
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5		# x2[j] += A[i][j] * y_2[i]
	vmovsd	%xmm5, (%rdx,%r11,8)
	incq	%r11
	jmp	.Lscalar

.Lscalardone:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2	# x1[i] += dot
	vmovsd	%xmm2, (%rsi,%r10,8)
	leaq	(%r9,%rdi,8), %r9		# advance A row pointer by 8*n
	incq	%r10
	jmp	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
