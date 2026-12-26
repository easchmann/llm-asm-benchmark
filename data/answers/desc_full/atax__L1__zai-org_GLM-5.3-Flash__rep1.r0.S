# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A: m x n row-major, A[i*n + j]
# tmp[i] = sum_j A[i][j]*x[j];  y[j] += A[i][j]*tmp[i];  y zeroed first.
# GNU assembler, AT&T syntax, System V AMD64.
# AVX/AVX2 used for 4-wide doubles; AVX-512 not used; no function calls.

	.text
	.globl atax
	.type atax, @function
atax:
	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	mov	r11, rsi
	shl	r11, 3			# r11 = n*8  (row/vec span in bytes)
	mov	r10, r11
	and	r10, -32		# r10 = bytes covered by full 32-byte vectors (k)

	# ---------------- zero y ----------------
	vpxor	xmm0, xmm0, xmm0	# zero = 0.0 (also zeroes ymm0 upper)
	xor	eax, eax
.Lzero_vec:
	cmp	rax, r10
	jae	.Lzero_scalar
	vmovups	[r8 + rax], ymm0
	add	rax, 32
	jmp	.Lzero_vec
.Lzero_scalar:
	cmp	rax, r11
	jae	.Lzero_done
	vmovsd	[r8 + rax], xmm0
	add	rax, 8
	jmp	.Lzero_scalar
.Lzero_done:

	# ------------- main loop over rows -------------
.Lrow_loop:
	# --- tmp[i] = sum_j A[i][j] * x[j] ---
	vxorpd	ymm0, ymm0, ymm0
	xor	eax, eax
.Ldot_vec:
	cmp	rax, r10
	jae	.Ldot_hsum
	vmovups	ymm1, [rdx + rax]		# A[i][j..j+3]
	vmulpd	ymm1, ymm1, [rcx + rax]		# *= x[j..j+3]
	vaddpd	ymm0, ymm0, ymm1
	add	rax, 32
	jmp	.Ldot_vec
	# horizontal sum of ymm0 -> xmm0
.Ldot_hsum:
	vextractf128 xmm1, ymm0, 1
	vaddpd	xmm0, xmm0, xmm1
	vunpckhpd xmm1, xmm0, xmm0
	vaddsd	xmm0, xmm0, xmm1
	# scalar tail (n % 4 elements)
.Ldot_tail:
	cmp	rax, r11
	jae	.Ldot_done
	vmovsd	xmm1, [rdx + rax]
	vmulsd	xmm1, xmm1, [rcx + rax]
	vaddsd	xmm0, xmm0, xmm1
	add	rax, 8
	jmp	.Ldot_tail
.Ldot_done:
	vmovsd	[r9], xmm0		# tmp[i]
	vbroadcastsd ymm2, xmm0		# broadcast tmp[i]

	add	r9, 8			# advance tmp pointer

	# --- y[j] += A[i][j] * tmp[i] for all j ---
	xor	eax, eax
.Lax_vec:
	cmp	rax, r10
	jae	.Lax_tail
	vmovups	ymm1, [rdx + rax]	# A[i][j..j+3]
	vmulpd	ymm1, ymm1, ymm2	# *= tmp[i]
	vaddpd	ymm1, ymm1, [r8 + rax]	# += y[j..j+3]
	vmovups	[r8 + rax], ymm1
	add	rax, 32
	jmp	.Lax_vec
	# scalar tail
.Lax_tail:
	cmp	rax, r11
	jae	.Lax_done
	vmovsd	xmm1, [rdx + rax]
	vmulsd	xmm1, xmm1, xmm2
	vaddsd	xmm1, xmm1, [r8 + rax]
	vmovsd	[r8 + rax], xmm1
	add	rax, 8
	jmp	.Lax_tail
.Lax_done:
	add	rdx, r11		# advance row pointer to A[i+1]
	dec	rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size atax, .-atax
