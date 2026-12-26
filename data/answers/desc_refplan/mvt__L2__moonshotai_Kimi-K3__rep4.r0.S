	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
# r10 = i, r11 = j, rax = n & -4
# ymm2 = dot-product accumulator (row i . y_1)
# ymm3 = y_2[i] broadcast
# ymm4, ymm5 = temporaries

mvt:
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4 (vector limit)
	xorl	%r10d, %r10d			# i = 0

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone
	vxorpd	%ymm2, %ymm2, %ymm2		# sum = 0
	vbroadcastsd	(%r8,%r10,8), %ymm3	# ymm3 = y_2[i] (all lanes)
	xorl	%r11d, %r11d			# j = 0

.Lvec_loop:
	cmpq	%rax, %r11
	jge	.Lvec_done
	vmovupd	(%r9,%r11,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5		# y_1[j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2		# sum += A[i][j..j+3] * y_1[j..j+3]
	vmovupd	(%rdx,%r11,8), %ymm5		# x2[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5		# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	vmovupd	%ymm5, (%rdx,%r11,8)
	addq	$4, %r11
	jmp	.Lvec_loop

.Lvec_done:
	# horizontal reduction of ymm2 into xmm2 (low lane)
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2		# [a+c, b+d]
	vunpckhpd	%xmm2, %xmm2, %xmm4	# [b+d, b+d]
	vaddsd	%xmm4, %xmm2, %xmm2		# low = a+b+c+d (0 if no vector iters)

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lscalar_done
	vmovsd	(%r9,%r11,8), %xmm4		# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm5	# A[i][j] * y_1[j]
	vaddsd	%xmm5, %xmm2, %xmm2		# sum += ...
	vmulsd	%xmm3, %xmm4, %xmm4		# A[i][j] * y_2[i] (xmm3 low = y_2[i])
	vaddsd	(%rdx,%r11,8), %xmm4, %xmm4	# x2[j] += ...
	vmovsd	%xmm4, (%rdx,%r11,8)
	incq	%r11
	jmp	.Lscalar_loop

.Lscalar_done:
	vaddsd	(%rsi,%r10,8), %xmm2, %xmm2	# x1[i] += sum
	vmovsd	%xmm2, (%rsi,%r10,8)
	leaq	(%r9,%rdi,8), %r9		# advance A row pointer by 8*n bytes
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
