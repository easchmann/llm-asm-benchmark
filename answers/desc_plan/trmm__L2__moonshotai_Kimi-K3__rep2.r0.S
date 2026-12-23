# trmm: B = alpha * A^T * B  (in place)
#   A: m x m unit lower triangular (only strictly-lower entries are read)
#   B: m x n, row-major, overwritten
#
# System V AMD64:
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# In-place strategy: new row i needs only ORIGINAL rows i..m-1, so rows are
# processed in ascending i order; no workspace is required.
#
#   new B[i][:] = alpha * ( B[i][:] + sum_{k=i+1}^{m-1} A[k][i] * B[k][:] )
#
# Register allocation:
#   rdi = m            rsi = n            rdx = A base      rcx = B base
#   r13 = 8*m (A row stride, bytes)      r11 = 8*n (B row stride, bytes)
#   r12 = i            r14 = &B[i][0]     rbp = &A[i+1][i] (valid only if i<m-1)
#   rbx = byte column offset j           r10 = n>>3 per row
#   r9  = k-count (= m-1-i) per chunk    r15 = running &A[k][i]
#   r8  = running &B[k][0]+0 base        rax = scratch
#   ymm1 = alpha x4    ymm2/ymm5 = accumulators
#   ymm3 = A[k][i] x4  ymm4/ymm6 = temps
#   scalar path uses xmm0 (alpha), xmm2 (acc), xmm3 (coef), xmm4 (temp)

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	leaq	0(,%rdi,8), %r13		# r13 = 8*m
	leaq	0(,%rsi,8), %r11		# r11 = 8*n
	vbroadcastsd %xmm0, %ymm1		# ymm1 = {alpha,alpha,alpha,alpha} (AVX2)
	xorl	%r12d, %r12d			# i = 0
	movq	%rcx, %r14			# r14 = &B[0][0]

# ---------------------------------------------------------------------------
# Outer loop over rows i = 0 .. m-1
# ---------------------------------------------------------------------------
.Lrow:
	# rbp = A + 8*((i+1)*m + i)  = &A[i+1][i]
	leaq	1(%r12), %rax
	imulq	%rdi, %rax			# rax = (i+1)*m
	addq	%r12, %rax			# rax = (i+1)*m + i
	leaq	(%rdx,%rax,8), %rbp

	movq	%rsi, %r10
	shrq	$3, %r10			# r10 = floor(n/8) 8-wide blocks
	xorl	%ebx, %ebx			# j = 0 (byte offset)

# ------------------------- Phase A: 8 columns per pass ---------------------
	testq	%r10, %r10
	jz	.Lblk8_done

	.p2align 4
.Lblk8:
	movq	%rbp, %r15			# &A[k][i],  k starts at i+1
	leaq	(%r14,%r11), %r8		# &B[k][0], k starts at i+1
	movq	%rdi, %r9
	subq	%r12, %r9
	decq	%r9				# r9 = m-1-i

	vmovupd	(%r14,%rbx), %ymm2		# acc0 = B[i][j  ..j+3]
	vmovupd	32(%r14,%rbx), %ymm5		# acc1 = B[i][j+4..j+7]

	testq	%r9, %r9
	jz	.Lk8_done

	.p2align 4
.Lk8:
	vbroadcastsd (%r15), %ymm3		# ymm3 = A[k][i] x4
	vmulpd	(%r8,%rbx), %ymm3, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2		# acc0 += A[k][i]*B[k][j..j+3]
	vmulpd	32(%r8,%rbx), %ymm3, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5		# acc1 += A[k][i]*B[k][j+4..j+7]
	addq	%r13, %r15			# next A row
	addq	%r11, %r8			# next B row
	decq	%r9
	jnz	.Lk8

.Lk8_done:
	vmulpd	%ymm1, %ymm2, %ymm2		# acc0 *= alpha
	vmulpd	%ymm1, %ymm5, %ymm5		# acc1 *= alpha
	vmovupd	%ymm2, (%r14,%rbx)
	vmovupd	%ymm5, 32(%r14,%rbx)

	addq	$64, %rbx
	decq	%r10
	jnz	.Lblk8

.Lblk8_done:
# ------------------------- Phase B: one 4-column pass ----------------------
	testq	$4, %rsi			# leftover (n mod 8) >= 4 ?
	jz	.Lblk4_done

	movq	%rbp, %r15
	leaq	(%r14,%r11), %r8
	movq	%rdi, %r9
	subq	%r12, %r9
	decq	%r9

	vmovupd	(%r14,%rbx), %ymm2		# acc = B[i][j..j+3]

	testq	%r9, %r9
	jz	.Lk4_done

	.p2align 4
.Lk4:
	vbroadcastsd (%r15), %ymm3
	vmulpd	(%r8,%rbx), %ymm3, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	%r13, %r15
	addq	%r11, %r8
	decq	%r9
	jnz	.Lk4

.Lk4_done:
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rbx)

	addq	$32, %rbx

.Lblk4_done:
# ------------------------- Phase C: scalar tail (n & 3) --------------------
	movq	%rsi, %rax
	andq	$3, %rax
	jz	.Ltail_done

.Ltail:
	movq	%rbp, %r15
	leaq	(%r14,%r11), %r8
	movq	%rdi, %r9
	subq	%r12, %r9
	decq	%r9

	vmovsd	(%r14,%rbx), %xmm2		# acc = B[i][j]

	testq	%r9, %r9
	jz	.Lk1_done

	.p2align 4
.Lk1:
	vmovsd	(%r15), %xmm3			# A[k][i]
	vmulsd	(%r8,%rbx), %xmm3, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2		# acc += A[k][i]*B[k][j]
	addq	%r13, %r15
	addq	%r11, %r8
	decq	%r9
	jnz	.Lk1

.Lk1_done:
	vmulsd	%xmm0, %xmm2, %xmm2		# acc *= alpha
	vmovsd	%xmm2, (%r14,%rbx)

	addq	$8, %rbx
	decq	%rax
	jnz	.Ltail

.Ltail_done:
# ------------------------- advance to next row -----------------------------
	addq	%r11, %r14			# r14 = &B[i+1][0]
	incq	%r12
	cmpq	%rdi, %r12
	jb	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
