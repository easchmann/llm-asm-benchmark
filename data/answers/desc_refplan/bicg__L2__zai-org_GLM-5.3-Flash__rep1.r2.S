# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes s = A^T r (length m) and q = A p (length n), where A is an
# n x m row-major matrix.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, AVX (no AVX-512).

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Args: rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	#       7th arg (r) is on the stack at 8(%rsp)
	movq	8(%rsp), %r10		# r10 = r

	# r11 = m & -4   (number of columns handled by the 4-wide vector part)
	movq	%rdi, %r11
	andq	$-4, %r11

	# ---- 1. Clear s (undefined on entry) ----
	vpxor	%ymm0, %ymm0, %ymm0	# zero vector / scalar source
	xorq	%rax, %rax
.Lclear_vec:
	cmpq	%r11, %rax
	jae	.Lclear_scalar
	vmovups	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lclear_done
	vmovsd	%xmm0, (%rcx,%rax,8)	# xmm0 is the zeroed low half of ymm0
	incq	%rax
	jmp	.Lclear_scalar
.Lclear_done:

	# ---- 2. Main loop over the n rows ----
.Lrow:
	vpxor	%ymm2, %ymm2, %ymm2	# ymm2 = running sum of A[i][*] * p[*]
	vbroadcastsd	(%r10), %ymm3	# ymm3 = r[i] broadcast to all lanes

	xorq	%rax, %rax		# j = 0

	# Vector part: j < m & -4, step 4
.Lvec:
	cmpq	%r11, %rax
	jae	.Lscalar
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i][j..j+3]
	vmovupd	(%r9,%rax,8),  %ymm1	# p[j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm4	# A[i][j..j+3] * p[j..j+3]
	vaddpd	%ymm4, %ymm2, %ymm2	# accumulate into the q-sum
	vmulpd	%ymm0, %ymm3, %ymm4	# A[i][j..j+3] * r[i]
	vmovupd	(%rcx,%rax,8), %ymm5	# s[j..j+3]
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..j+3] += A[i][j..j+3] * r[i]
	addq	$4, %rax
	jmp	.Lvec

	# Reduce ymm2 to a scalar: lanes = [a0, a1 | a2, a3]
.Lscalar:
	vextractf128	$1, %ymm2, %xmm0	# xmm0 = [a2, a3]
	vaddpd	%xmm0, %xmm2, %xmm2	# xmm2 = [a0+a2, a1+a3]
	vhaddpd	%xmm2, %xmm2, %xmm2	# xmm2 = [sum, sum]  (one step only!)

	# Scalar tail: j from r11 (or 0) to m-1
.Lsc_loop:
	cmpq	%rdi, %rax
	jae	.Lsc_done
	vmovsd	(%rdx,%rax,8), %xmm0		# xmm0 = A[i][j]
	vmovsd	(%r9,%rax,8), %xmm4		# xmm4 = p[j]
	vmulsd	%xmm4, %xmm0, %xmm4		# xmm4 = A[i][j] * p[j]
	vaddsd	%xmm4, %xmm2, %xmm2		# sum += A[i][j] * p[j]
	vmulsd	%xmm3, %xmm0, %xmm1		# xmm1 = A[i][j] * r[i]
	vmovsd	(%rcx,%rax,8), %xmm5		# xmm5 = s[j]
	vaddsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rax,8)		# s[j] += A[i][j] * r[i]
	incq	%rax
	jmp	.Lsc_loop
.Lsc_done:
	vmovsd	%xmm2, (%r8)			# q[i] = sum

	# Advance to the next row
	leaq	(%rdx,%rdi,8), %rdx		# A += 8 * m bytes
	addq	$8, %r10			# r++
	addq	$8, %r8				# q++
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
