# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V ABI: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
# Uses only caller-saved registers; AVX (no AVX-512, no FMA).
#
# Previous bug fix: the old lane reduction did
#   extract+add  -> {a0+a2, a1+a3}
#   vhaddpd      -> {total, total}
#   unpckhpd+addsd -> total + total = 2*total   (double counting!)
# The vhaddpd already sums both lanes of its source; the extra unpcklpd/addsd
# added the total to itself. Now vhaddpd's result is used directly as the scalar.

	.text
	.globl atax
	.type atax, @function
atax:
	# r11 = n & ~3  (end of 4-wide vector parts)
	mov	%rsi, %r11
	and	$-4, %r11
	# rax = 8*n  (row stride of A in bytes)
	mov	%rsi, %rax
	shl	$3, %rax
	# zero vector for clearing y
	vxorpd	%xmm3, %xmm3, %xmm3

# ---- 1. clear y (its initial contents are undefined) ----
	xor	%r10d, %r10d
.Lclear_vec:
	cmp	%r11, %r10
	jae	.Lclear_tail
	vmovupd	%ymm3, (%r8,%r10,8)
	add	$4, %r10
	jmp	.Lclear_vec
.Lclear_tail:
	cmp	%rsi, %r10
	jae	.Lrow_loop_top
	vmovsd	%xmm3, (%r8,%r10,8)
	inc	%r10
	jmp	.Lclear_tail

# ---- 2. row loop: rdi = remaining rows, rdx = A + 8*n*i, r9 = &tmp[i] ----
.Lrow_loop_top:
	test	%rdi, %rdi
	je	.Ldone

	# --- 2a. dot product s = sum_j A[i][j]*x[j] ---
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%r10d, %r10d
.Ldot_vec:
	cmp	%r11, %r10
	jae	.Ldot_reduce
	vmovupd	(%rdx,%r10,8), %ymm1
	vmovupd	(%rcx,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r10
	jmp	.Ldot_vec
.Ldot_reduce:
	# combine the four lanes into a single scalar sum
	# xmm0 = {a0, a1, a2, a3}
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# xmm0 = {a0+a2, a1+a3}
	vhaddpd	%xmm0, %xmm0, %xmm0
	# xmm0 = {total, total}  (vhaddpd already summed all four lanes)
.Ldot_tail:
	cmp	%rsi, %r10
	jae	.Ldot_store
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r10
	jmp	.Ldot_tail

	# --- 2b. tmp[i] = s ---
.Ldot_store:
	vmovsd	%xmm0, (%r9)

	# --- 2c. y[j] += A[i][j] * s ---
	vbroadcastsd (%r9), %ymm4
	xor	%r10d, %r10d
.Lupd_vec:
	cmp	%r11, %r10
	jae	.Lupd_tail
	vmovupd	(%rdx,%r10,8), %ymm1
	vmovupd	(%r8,%r10,8), %ymm2
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	add	$4, %r10
	jmp	.Lupd_vec
.Lupd_tail:
	cmp	%rsi, %r10
	jae	.Lnext_row
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	(%r8,%r10,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r10,8)
	inc	%r10
	jmp	.Lupd_tail

	# --- 2d. advance row pointer and tmp pointer ---
.Lnext_row:
	add	%rax, %rdx
	add	$8, %r9
	dec	%rdi
	jmp	.Lrow_loop_top

.Ldone:
	vzeroupper
	ret
	.size atax, .-atax
