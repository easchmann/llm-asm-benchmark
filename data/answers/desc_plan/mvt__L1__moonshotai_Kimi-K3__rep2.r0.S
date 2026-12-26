/* mvt:  x1[i] += dot(A[i][:], y_1),  x2[i] += dot(A[:][i], y_2)
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Single fused pass over the rows of A: for each row i, one inner loop
 * over j accumulates the row dot product (for x1[i]) in ymm0/ymm1 and
 * simultaneously performs x2[j] += A[i][j] * y_2[i] (y_2[i] broadcast in
 * ymm2).  AVX only, no FMA, no calls, no callee-saved registers used.
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	xor	%r10d, %r10d			# i = 0

.Lrow:
	# ---- per-row setup ----
	vxorpd	%ymm0, %ymm0, %ymm0		# acc0 = 0
	vxorpd	%ymm1, %ymm1, %ymm1		# acc1 = 0
	vbroadcastsd (%r8,%r10,8), %ymm2	# ymm2 = {y_2[i],y_2[i],y_2[i],y_2[i]}
	xor	%r11d, %r11d			# j = 0

	# ---- Phase A: 8 elements per iteration, count = n >> 3 ----
	mov	%rdi, %rax
	shr	$3, %rax
	test	%rax, %rax
	jz	.LphaseB
.LphaseA_loop:
	vmovupd	(%r9,%r11,8), %ymm3		# A[i][j..j+3]
	vmovupd	32(%r9,%r11,8), %ymm4		# A[i][j+4..j+7]
	vmulpd	(%rcx,%r11,8), %ymm3, %ymm5	# A * y_1
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rcx,%r11,8), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	%ymm2, %ymm3, %ymm5		# A * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm5, %ymm5	# += x2[j..j+3]
	vmovupd	%ymm5, (%rdx,%r11,8)
	vmulpd	%ymm2, %ymm4, %ymm6
	vaddpd	32(%rdx,%r11,8), %ymm6, %ymm6	# += x2[j+4..j+7]
	vmovupd	%ymm6, 32(%rdx,%r11,8)
	add	$8, %r11
	dec	%rax
	jnz	.LphaseA_loop

	# ---- Phase B: one 4-vector step if bit 2 of n is set ----
.LphaseB:
	test	$4, %edi
	jz	.Lreduce
	vmovupd	(%r9,%r11,8), %ymm3
	vmulpd	(%rcx,%r11,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm2, %ymm3, %ymm5
	vaddpd	(%rdx,%r11,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)
	add	$4, %r11

	# ---- horizontal reduction of ymm1+ymm0 into xmm0 low lane ----
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0[0] = sum so far

	# ---- Phase C: scalar tail, count = n & 3 ----
	mov	%edi, %eax
	and	$3, %eax
	jz	.Ltail_done
.LphaseC_loop:
	vmovsd	(%r9,%r11,8), %xmm3		# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm3, %xmm5	# A[i][j] * y_1[j]
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	%xmm2, %xmm3, %xmm3		# A[i][j] * y_2[i] (xmm2 low lane)
	vaddsd	(%rdx,%r11,8), %xmm3, %xmm3	# += x2[j]
	vmovsd	%xmm3, (%rdx,%r11,8)
	add	$1, %r11
	dec	%eax
	jnz	.LphaseC_loop
.Ltail_done:

	# ---- x1[i] += sum ----
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	# ---- advance to next row ----
	leaq	(,%rdi,8), %rax			# row stride = 8*n bytes
	add	%rax, %r9			# r9 already holds A on entry
	add	$1, %r10
	cmp	%rdi, %r10
	jb	.Lrow

	vzeroupper
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
