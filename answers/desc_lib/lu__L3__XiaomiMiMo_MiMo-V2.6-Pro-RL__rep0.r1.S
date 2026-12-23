/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorisation with partial pivoting, row-major storage.
 *   - A : n x n, element (i,j) is A[i*n + j]   (input and output)
 *   - ipiv : n longs (output only)
 *   - returns 0, or (k+1) for the first column k whose largest |entry| is 0.
 *
 * System V AMD64: rdi = n, rsi = A, rdx = ipiv, return value in rax.
 * No calls.  SSE2 + AVX + AVX2 only.  Callee-saved registers are preserved.
 */

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	xorl	%r9d, %r9d		# info = 0
	testq	%rdi, %rdi
	jle	.Lreturn

	movq	%rdi, %r8
	shlq	$3, %r8			# r8  = row stride in bytes = 8*n
	xorl	%r10d, %r10d		# r10 = k = 0
	xorl	%r12d, %r12d		# r12 = 8*k
	movq	%rsi, %r11		# r11 = pointer to row k (A + k*(8*n))

.Lk_loop:
	/* ---------------- find pivot row p in column k ---------------- */
	leaq	(%r11,%r12), %r13	# r13 = &A[k*n + k]
	vmovsd	(%r13), %xmm0		# best = A[k*n+k]
	vandpd	.Labs(%rip), %xmm0, %xmm0	# best = |best|
	movq	%r10, %r15		# p = k
	addq	%r8, %r13		# r13 = &A[(k+1)*n + k]
	leaq	1(%r10), %rax		# i = k+1

.Lsearch:
	cmpq	%rdi, %rax
	jge	.Lsearch_done
	vmovsd	(%r13), %xmm1		# v = A[i*n+k]
	vandpd	.Labs(%rip), %xmm1, %xmm1	# v = |v|
	vcomisd	%xmm0, %xmm1		# compare v (xmm1) against best (xmm0)
	jbe	.Lsearch_cont		# not strictly greater -> keep old
	vmovapd	%xmm1, %xmm0		# best = v
	movq	%rax, %r15		# p = i
.Lsearch_cont:
	addq	%r8, %r13
	incq	%rax
	jmp	.Lsearch

.Lsearch_done:
	movq	%r15, (%rdx,%r10,8)	# ipiv[k] = p

	/* best == 0  <=>  all entries of the column are zero  <=>  pivot == 0 */
	vmovq	%xmm0, %rax		# |x| is never negative: zero iff bits are zero
	testq	%rax, %rax
	jnz	.Lpivot_ok
	testq	%r9, %r9		# remember the first singular column only
	jnz	.Lnext_k
	leaq	1(%r10), %r9		# info = k+1
	jmp	.Lnext_k

.Lpivot_ok:
	/* ---------------- swap rows k and p (full rows) ---------------- */
	cmpq	%r10, %r15
	je	.Lno_swap
	movq	%r15, %rax
	subq	%r10, %rax		# p - k
	imulq	%r8, %rax
	addq	%r11, %rax		# rax = pointer to row p
	movq	%rdi, %rcx		# rcx = n
	movq	%r11, %r13		# ptr into row k
	movq	%rax, %r14		# ptr into row p

.Lswap_vec:
	cmpq	$4, %rcx
	jb	.Lswap_tail
	vmovupd	(%r13), %ymm1
	vmovupd	(%r14), %ymm2
	vmovupd	%ymm2, (%r13)
	vmovupd	%ymm1, (%r14)
	addq	$32, %r13
	addq	$32, %r14
	subq	$4, %rcx
	jmp	.Lswap_vec

.Lswap_tail:
	testq	%rcx, %rcx
	jz	.Lno_swap
.Lswap_sca:
	vmovsd	(%r13), %xmm1
	vmovsd	(%r14), %xmm2
	vmovsd	%xmm2, (%r13)
	vmovsd	%xmm1, (%r14)
	addq	$8, %r13
	addq	$8, %r14
	decq	%rcx
	jnz	.Lswap_sca

.Lno_swap:
	/* ------- divide column k below the diagonal, update trailing ------- */
	vmovsd	(%r11,%r12), %xmm2	# pivot = A[k*n+k]  (kept in xmm2)
	leaq	(%r11,%r8), %r13	# r13 = pointer to row k+1
	leaq	1(%r10), %rax		# i = k+1

.Lrow_loop:
	cmpq	%rdi, %rax
	jge	.Lnext_k

	vmovsd	(%r13,%r12), %xmm1	# x = A[i*n+k]
	vdivsd	%xmm2, %xmm1, %xmm1	# f = x / pivot
	vmovsd	%xmm1, (%r13,%r12)	# A[i*n+k] = f

	movq	%rdi, %rcx
	subq	%r10, %rcx
	decq	%rcx			# rcx = n-k-1 elements to update
	testq	%rcx, %rcx
	jz	.Lrow_next
	vbroadcastsd %xmm1, %ymm0	# ymm0 = f
	leaq	8(%r13,%r12), %r15	# r15 = &A[i*n + k+1]
	leaq	8(%r11,%r12), %r14	# r14 = &A[k*n + k+1]

.Lupd_vec:
	cmpq	$4, %rcx
	jb	.Lupd_2
	vmovupd	(%r15), %ymm3
	vmovupd	(%r14), %ymm4
	vmulpd	%ymm0, %ymm4, %ymm4	# f * A[k*n+j]
	vsubpd	%ymm4, %ymm3, %ymm3	# A[i*n+j] - that
	vmovupd	%ymm3, (%r15)
	addq	$32, %r15
	addq	$32, %r14
	subq	$4, %rcx
	jmp	.Lupd_vec

.Lupd_2:
	cmpq	$2, %rcx
	jb	.Lupd_1
	vmovupd	(%r15), %xmm3
	vmovupd	(%r14), %xmm4
	vmulpd	%xmm0, %xmm4, %xmm4
	vsubpd	%xmm4, %xmm3, %xmm3
	vmovupd	%xmm3, (%r15)
	addq	$16, %r15
	addq	$16, %r14
	subq	$2, %rcx

.Lupd_1:
	testq	%rcx, %rcx
	jz	.Lrow_next
	vmovsd	(%r15), %xmm3
	vmovsd	(%r14), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15)

.Lrow_next:
	incq	%rax			# i++
	addq	%r8, %r13		# next row
	jmp	.Lrow_loop

	/* ---------------- next column ---------------- */
.Lnext_k:
	addq	%r8, %r11		# advance row-k pointer
	addq	$8, %r12		# 8*(k+1)
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lk_loop

.Lreturn:
	movq	%r9, %rax		# 0, or k+1 of the first singular column
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	lu, .-lu

	.section	.rodata
	.align	16
.Labs:					# |x| mask for doubles
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
