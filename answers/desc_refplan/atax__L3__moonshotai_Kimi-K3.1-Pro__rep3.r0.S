	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
	movq	%rsi, %r11
	andq	$-4, %r11		# r11 = n rounded down to a multiple of 4

	# Clear all n elements of y.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d

.Lclear_y_vector:
	cmpq	%r11, %r10
	jge	.Lclear_y_tail
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_y_vector

.Lclear_y_tail:
	cmpq	%rsi, %r10
	jge	.Lclear_y_done
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_y_tail

.Lclear_y_done:
	testq	%rdi, %rdi
	jz	.Ldone

.Lrow_loop:
	# Compute tmp[i] = dot(A[i,*], x).
	xorl	%r10d, %r10d
	vxorpd	%ymm0, %ymm0, %ymm0

.Ldot_vector:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1
	vmovupd	(%rcx,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vector

.Ldot_reduce:
	# Add the high two lanes to the low two, then add the two
	# remaining lanes to obtain a scalar sum in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ldot_tail:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %r10
	jmp	.Ldot_tail

.Ldot_done:
	vmovsd	%xmm0, (%r9)
	vbroadcastsd	(%r9), %ymm2	# Broadcast the scalar row result.

	# y[j] += A[i,j] * tmp[i] for every column j.
	xorl	%r10d, %r10d

.Lupdate_y_vector:
	cmpq	%r11, %r10
	jge	.Lupdate_y_tail
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%r8,%r10,8), %ymm3
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupdate_y_vector

.Lupdate_y_tail:
	cmpq	%rsi, %r10
	jge	.Lrow_done
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r8,%r10,8), %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupdate_y_tail

.Lrow_done:
	leaq	(%rdx,%rsi,8), %rdx	# Advance A by one row (8*n bytes).
	addq	$8, %r9			# Advance to tmp[i+1].
	decq	%rdi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
