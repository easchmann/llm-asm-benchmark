# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# AT&T syntax, x86-64 System V, GNU assembler.
# Uses AVX (256-bit), no FMA, no AVX-512, no calls, no stack use.

	.text
	.globl	atax
	.p2align 4
atax:
# arguments: m=%rdi  n=%rsi  A=%rdx  x=%rcx  y=%r8  tmp=%r9
	movq	%rsi, %r11		# r11 = n
	andq	$-4, %r11		# r11 = n & ~3  (end of vector part)
	vpxor	%xmm4, %xmm4, %xmm4	# zero (low 128 zeroes upper too -> ymm4 = 0)

# ------------------------------------------------------------------
# 1. Clear y (its initial contents are undefined)
# ------------------------------------------------------------------
	xorq	%r10, %r10		# j = 0
.Lcl_vec:
	cmpq	%r11, %r10
	jae	.Lcl_scal
	vmovupd	%ymm4, (%r8,%r10,8)	# y[j..j+3] = 0
	addq	$4, %r10
	jmp	.Lcl_vec
.Lcl_scal:
	cmpq	%rsi, %r10
	jae	.Lrow
	vmovsd	%xmm4, (%r8,%r10,8)	# y[j] = 0
	incq	%r10
	jmp	.Lcl_scal

# ------------------------------------------------------------------
# 2. Row loop (rdx = A + 8*n*i, r9 = tmp + i, rdi counts rows down)
# ------------------------------------------------------------------
.Lrow:
	xorq	%r10, %r10		# j = 0
	vxorpd	%xmm0, %xmm0, %xmm0	# accumulator = 0 (all lanes)

	# --- dot product: vector part, 4 lanes of partial sums ---
.Ldot_vec:
	cmpq	%r11, %r10
	jae	.Ldot_red
	vmovupd	(%rdx,%r10,8), %ymm1	# A[i][j..j+3]
	vmovupd	(%rcx,%r10,8), %ymm2	# x[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r10
	jmp	.Ldot_vec

	# --- reduce the 4 lanes into one scalar sum ---
.Ldot_red:
	vextractf128	$1, %ymm0, %xmm1	# upper 2 lanes -> xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes 0+2, 1+3
	vpermilpd	$1, %xmm0, %xmm1	# swap low two lanes
	vaddsd	%xmm1, %xmm0, %xmm0	# final sum in xmm0

	# --- dot product: scalar part (last n mod 4 columns) ---
.Ldot_scal:
	cmpq	%rsi, %r10
	jae	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm1	# A[i][j]
	vmovsd	(%rcx,%r10,8), %xmm2	# x[j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	jmp	.Ldot_scal

.Ldot_done:
	vmovsd	%xmm0, (%r9)		# tmp[i] = s
	vbroadcastsd	(%r9), %ymm3	# all 4 lanes = s

	# --- y[j] += A[i][j] * s : vector part ---
	xorq	%r10, %r10
.Ly_vec:
	cmpq	%r11, %r10
	jae	.Ly_scal
	vmovupd	(%rdx,%r10,8), %ymm1	# A[i][j..j+3]
	vmulpd	%ymm3, %ymm1, %ymm1	# * s
	vmovupd	(%r8,%r10,8), %ymm2	# y[j..j+3]
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)	# store back
	addq	$4, %r10
	jmp	.Ly_vec

	# --- y[j] += A[i][j] * s : scalar part ---
.Ly_scal:
	cmpq	%rsi, %r10
	jae	.Lnext
	vmovsd	(%rdx,%r10,8), %xmm1	# A[i][j]
	vmulsd	%xmm3, %xmm1, %xmm1	# * s
	vmovsd	(%r8,%r10,8), %xmm2	# y[j]
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)
	incq	%r10
	jmp	.Ly_scal

	# --- advance to next row ---
.Lnext:
	movq	%rsi, %rax
	salq	$3, %rax		# 8*n
	addq	%rax, %rdx		# A -> next row
	addq	$8, %r9			# tmp[i] -> tmp[i+1]
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	ret
