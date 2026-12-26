	.section .text
	.globl atax
	.type atax, @function
atax:
	# r11 = n rounded down to a multiple of 4.
	movq	%rsi, %r11
	andq	$-4, %r11

	# Clear y[0..n-1].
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
	jge	.Lrow_initial_test
	vmovsd	%xmm0, (%r8,%r10,8)
	incq	%r10
	jmp	.Lclear_y_tail

.Lrow_initial_test:
	testq	%rdi, %rdi
	jle	.Lreturn

.Lrow_loop:
	# Compute tmp[i] = dot(A[i], x).
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d

.Ldot_vector:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	(%rcx,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vector

.Ldot_reduce:
	# Add the high two lanes to the low two lanes, then add
	# the remaining two lanes to produce one scalar sum.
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
	incq	%r10
	jmp	.Ldot_tail

.Ldot_done:
	vmovsd	%xmm0, (%r9)

	# Compute y[j] += A[i][j] * tmp[i].
	vbroadcastsd	(%r9), %ymm2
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
	jge	.Lnext_row
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r8,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	incq	%r10
	jmp	.Lupdate_y_tail

.Lnext_row:
	leaq	(%rdx,%rsi,8), %rdx
	addq	$8, %r9
	decq	%rdi
	jg	.Lrow_loop

.Lreturn:
	vzeroupper
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
