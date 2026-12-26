# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A: m x n row-major, A[i*n + j]
# tmp[i] = sum_j A[i][j]*x[j];  y[j] += A[i][j]*tmp[i];  y zeroed first.
# GNU assembler, AT&T syntax, System V AMD64.
# AVX used for 4-wide doubles; AVX-512 not used; no function calls.

	.text
	.globl atax
	.type atax, @function
atax:
	# %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
	leaq	(,%rsi,8), %r11		# %r11 = n*8 (row span in bytes)
	movq	%r11, %r10
	andq	$-32, %r10		# %r10 = bytes covered by full 32-byte vectors

	# ---------------- zero y ----------------
	vpxor	%xmm0, %xmm0, %xmm0	# zero = 0.0 (upper YMM half also zeroed)
	xorl	%eax, %eax
.Lzero_vec:
	cmpq	%r10, %rax
	jae	.Lzero_scalar
	vmovups	%ymm0, (%r8,%rax)	# store full 32 bytes of zeros
	addq	$32, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%r11, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%r8,%rax)	# scalar zeros for tail (n % 4 elements)
	addq	$8, %rax
	jmp	.Lzero_scalar
.Lzero_done:

	# ------------- main loop over rows -------------
.Lrow_loop:
	# --- tmp[i] = sum_j A[i][j] * x[j] ---
	vxorpd	%xmm0, %xmm0, %xmm0	# acc = 0.0
	xorl	%eax, %eax
.Ldot_vec:
	cmpq	%r10, %rax
	jae	.Ldot_hsum
	vmovups	(%rdx,%rax), %ymm1	# A[i][j..j+3]
	vmulpd	(%rcx,%rax), %ymm1, %ymm1	# *= x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# acc += prod
	addq	$32, %rax
	jmp	.Ldot_vec
	# horizontal sum of ymm0 -> low lane of xmm0
.Ldot_hsum:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	# scalar tail (n % 4 elements)
.Ldot_tail:
	cmpq	%r11, %rax
	jae	.Ldot_done
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	(%rcx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ldot_tail
.Ldot_done:
	vmovsd	%xmm0, (%r9)		# tmp[i]
	addq	$8, %r9			# advance tmp pointer
	vbroadcastsd	%xmm0, %ymm2	# broadcast tmp[i] to all lanes

	# --- y[j] += A[i][j] * tmp[i] for all j ---
	xorl	%eax, %eax
.Lax_vec:
	cmpq	%r10, %rax
	jae	.Lax_tail
	vmovups	(%rdx,%rax), %ymm1	# A[i][j..j+3]
	vmovups	(%r8,%rax), %ymm3	# y[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1	# *= tmp[i]
	vaddpd	%ymm1, %ymm3, %ymm3	# += y[j..j+3]
	vmovups	%ymm3, (%r8,%rax)
	addq	$32, %rax
	jmp	.Lax_vec
	# scalar tail
.Lax_tail:
	cmpq	%r11, %rax
	jae	.Lax_done
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%r8,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax)
	addq	$8, %rax
	jmp	.Lax_tail
.Lax_done:
	addq	%r11, %rdx		# advance row pointer to A[i+1]
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size atax, .-atax
