# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# Args (System V): rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp.
# Uses only caller-saved registers; no calls; no stack usage.

	.text
	.globl	atax
	.type	atax, @function
atax:
	movq	%rsi, %r11
	andq	$-4, %r11		# r11 = n rounded down to a multiple of 4

# ---- clear y[0..n-1] (initial contents are undefined) ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%r10, %r10		# j = 0
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lclear_done
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar
.Lclear_done:

# ---- row loop: rdi = remaining rows, rdx = &A[i][0], r9 = &tmp[i] ----
.Lrow_loop:
	# dot product: s = sum_j A[i][j] * x[j]; 4-lane accumulator
	vxorpd	%ymm1, %ymm1, %ymm1
	xorq	%r10, %r10		# j = 0
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	(%rcx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	# fold the four lanes of ymm1 into the scalar lane of xmm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	(%rcx,%r10,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm1, (%r9)		# tmp[i] = s

	# y[j] += A[i][j] * s for all j
	vbroadcastsd	(%r9), %ymm3	# splat s to all lanes
	xorq	%r10, %r10		# j = 0
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%r8,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lupd_done
	vmovsd	(%rdx,%r10,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%r8,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lupd_done:

	# advance to the next row
	leaq	(%rdx,%rsi,8), %rdx	# rdx += 8*n (next row of A)
	addq	$8, %r9			# r9 -> tmp[i+1]
	decq	%rdi
	jg	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax

	.section .note.GNU-stack,"",@progbits
