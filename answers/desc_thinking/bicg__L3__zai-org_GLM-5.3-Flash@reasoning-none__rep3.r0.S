# ============================================================================
# bicg - double-precision BiCG kernel
#
#   void bicg(long m, long n, const double *A, double *s, double *q,
#             const double *p, const double *r)
#
# A is n x m, row-major: element (i,j) is A[i*m + j].
#   s[j] = sum_{i=0..n-1} A[i*m+j] * r[i]   (j = 0..m-1)   ->  s = A^T r
#   q[i] = sum_{j=0..m-1} A[i*m+j] * p[j]   (i = 0..n-1)   ->  q = A  p
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux):
#   m -> %rdi   n -> %rsi   A -> %rdx   s -> %rcx   q -> %r8   p -> %r9
#   r -> 8(%rsp)  (7th argument is passed on the stack)
#
# Uses AVX 256-bit vector instructions plus VEX-encoded scalar ops.
# No FMA3, no AVX-512, no function calls. Works for any m >= 1, n >= 1.
#
# Strategy: s is zeroed first (its initial contents are undefined), then
# every matrix row is traversed exactly once.  In that single pass over
# row i the dot product A[i][:]*p[:] accumulates into q[i] and the scaled
# row r[i]*A[i][:] is folded into s.  Rolling pointers for A, p and s
# advance by exactly 8*m bytes per row; the p and s pointers are wrapped
# back by the row stride, the A pointer flows straight into the next row.
# ============================================================================

	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function
bicg:
	endbr64

	mov	%rcx, %r10		# r10 = s  (rolling pointer into s)
	mov	8(%rsp), %rcx		# rcx = r  (rolling pointer into r)
	mov	%rdi, %r11
	shl	$3, %r11		# r11 = 8*m (row stride in bytes)

	# ------------------------------------------------------------------
	# s[0..m-1] = 0
	# ------------------------------------------------------------------
	mov	%rdi, %rax
	vxorpd	%xmm0, %xmm0, %xmm0	# zero vector (VEX-128 clears whole ymm0)
.Lzero_vec:
	cmp	$4, %rax
	jl	.Lzero_tail
	vmovupd	%ymm0, (%r10)
	add	$32, %r10
	sub	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	test	%rax, %rax
	jz	.Lzero_done
.Lzero_scalar:
	vmovsd	%xmm0, (%r10)
	add	$8, %r10
	dec	%rax
	jnz	.Lzero_scalar
.Lzero_done:
	sub	%r11, %r10		# wrap rolling s pointer back to s[0]

	test	%rsi, %rsi		# (defensive) n == 0 -> nothing to do
	je	.Lout

	# ------------------------------------------------------------------
	# Main loop over rows i = 0..n-1
	# ------------------------------------------------------------------
.Lrow:
	vbroadcastsd	(%rcx), %ymm13	# all lanes = r[i]

	vxorpd	%xmm0, %xmm0, %xmm0	# q accumulator 0
	vxorpd	%xmm1, %xmm1, %xmm1	# q accumulator 1
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar tail accumulator for q

	mov	%rdi, %rax		# column counter = m

.Lvector:				# ---- 8 doubles per iteration ----
	cmp	$8, %rax
	jl	.Ltail

	vmovupd	(%rdx), %ymm2		# A[i][j .. j+3]
	vmovupd	(%r9),  %ymm3		# p[j .. j+3]
	vmulpd	%ymm3, %ymm2, %ymm4	# A*p
	vaddpd	%ymm4, %ymm0, %ymm0	# accumulate q
	vmulpd	%ymm13, %ymm2, %ymm2	# r[i]*A
	vaddpd	(%r10), %ymm2, %ymm2	# s + r[i]*A
	vmovupd	%ymm2, (%r10)		# store s[j .. j+3]

	vmovupd	32(%rdx), %ymm2
	vmovupd	32(%r9),  %ymm3
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm13, %ymm2, %ymm2
	vaddpd	32(%r10), %ymm2, %ymm2
	vmovupd	%ymm2, 32(%r10)

	add	$64, %rdx
	add	$64, %r9
	add	$64, %r10
	sub	$8, %rax
	jmp	.Lvector

.Ltail:					# ---- 1..7 remaining doubles ----
	test	%rax, %rax
	jz	.Lhoriz
.Ltail_scalar:
	vmovsd	(%rdx), %xmm2		# A[i][j]
	vmulsd	(%r9), %xmm2, %xmm3	# A[i][j]*p[j]
	vaddsd	%xmm3, %xmm6, %xmm6	# q tail accumulator
	vmulsd	%xmm13, %xmm2, %xmm2	# r[i]*A[i][j]
	vaddsd	(%r10), %xmm2, %xmm2	# s[j] + r[i]*A[i][j]
	vmovsd	%xmm2, (%r10)		# store s[j]
	add	$8, %rdx
	add	$8, %r9
	add	$8, %r10
	dec	%rax
	jnz	.Ltail_scalar

.Lhoriz:
	# horizontal add of the two 256-bit q accumulators + scalar tail
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)		# q[i]

	add	$8, %r8			# q -> next element
	add	$8, %rcx		# r -> next element
	sub	%r11, %r9		# wrap p pointer back to p[0]
	sub	%r11, %r10		# wrap s pointer back to s[0]
	dec	%rsi
	jnz	.Lrow

.Lout:
	vzeroupper
	ret

	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
