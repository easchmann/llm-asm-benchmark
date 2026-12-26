# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# y = A^T (A x), with tmp holding the intermediate A x.
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (256-bit), no AVX-512, no FMA.

	.text
	.globl	atax
	.type	atax, @function
atax:
	# Arguments: m=%rdi  n=%rsi  A=%rdx  x=%rcx  y=%r8  tmp=%r9
	# %rdx walks row pointers of A (advances 8*n per row)
	# %rdi = remaining rows, %r9 walks tmp[], %r10 = column index j
	# %r11 = n & -4 (end of the 4-wide vector part)

	# r11 = n rounded down to multiple of 4
	mov	%rsi, %r11
	and	$-4, %r11

	# ---- 1. clear y (initial contents undefined) ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r10d, %r10d
	jmp	.Lcl_v_test
.Lcl_v_body:
	vmovupd	%ymm0, (%r8,%r10,8)
	add	$4, %r10
.Lcl_v_test:
	cmp	%r11, %r10
	jb	.Lcl_v_body
	jmp	.Lcl_s_test
.Lcl_s_body:
	vmovsd	%xmm0, (%r8,%r10,8)
	inc	%r10
.Lcl_s_test:
	cmp	%rsi, %r10
	jb	.Lcl_s_body

	# ---- 2. row loop ----
.Lrow:
	# --- (a) dot product s = sum_j A[i][j] * x[j] ---
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r10d, %r10d
	jmp	.Ldp_v_test
.Ldp_v_body:
	vmovupd	(%rdx,%r10,8), %ymm1
	vmovupd	(%rcx,%r10,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r10
.Ldp_v_test:
	cmp	%r11, %r10
	jb	.Ldp_v_body

	# reduce the four lanes to one scalar:
	#   xmm0 = [a0+a2, a1+a3], then one vhaddpd puts the full sum in the low lane
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0

	# scalar tail of the dot product
	jmp	.Ldp_s_test
.Ldp_s_body:
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	(%rcx,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r10
.Ldp_s_test:
	cmp	%rsi, %r10
	jb	.Ldp_s_body

	# --- (b) store s into tmp[i] ---
	vmovsd	%xmm0, (%r9)

	# --- (c) y[j] += A[i][j] * s for all j ---
	vbroadcastsd	(%r9), %ymm2
	xor	%r10d, %r10d
	jmp	.Lup_v_test
.Lup_v_body:
	vmovupd	(%rdx,%r10,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vmovupd	(%r8,%r10,8), %ymm3
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r10,8)
	add	$4, %r10
.Lup_v_test:
	cmp	%r11, %r10
	jb	.Lup_v_body
	jmp	.Lup_s_test
.Lup_s_body:
	vmovsd	(%rdx,%r10,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vmovsd	(%r8,%r10,8), %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r10,8)
	inc	%r10
.Lup_s_test:
	cmp	%rsi, %r10
	jb	.Lup_s_body

	# --- (d) advance row pointer / tmp pointer, next row ---
	lea	(%rdx,%rsi,8), %rdx
	add	$8, %r9
	dec	%rdi
	jnz	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax
