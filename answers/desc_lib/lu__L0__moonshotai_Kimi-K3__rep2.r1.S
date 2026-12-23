	.text
	.globl	lu
	.type	lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
# Register use:
#   r12 = n, r13 = A, r14 = ipiv, rbx = k, r15 = info
#   rax = p, rcx = &A[k*n] (row k), r8/r9/r10/r11/rdi/rsi/rdx = scratch

lu:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# A
	movq	%rdx, %r14		# ipiv
	xorl	%r15d, %r15d		# info = 0
	xorl	%ebx, %ebx		# k = 0
	testq	%r12, %r12
	jle	.Ldone

.Lk_loop:
	# rcx = &A[k*n]
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r13,%rax,8), %rcx

	# ---- pivot search: p = argmax_{i>=k} |A[i*n+k]| ----
	vmovsd	(%rcx,%rbx,8), %xmm0
	vandpd	.Labsmask(%rip), %xmm0, %xmm0	# maxabs = |A[k*n+k]|
	movq	%rbx, %rax			# p = k
	leaq	1(%rbx), %r8			# i = k+1
	cmpq	%r8, %r12
	jle	.Lsearch_done
	movq	%r8, %r9
	imulq	%r12, %r9
	addq	%rbx, %r9
	leaq	(%r13,%r9,8), %r9		# &A[i*n+k]
	movq	%r12, %r10
	shlq	$3, %r10			# stride = n*8 bytes
.Lsearch:
	vmovsd	(%r9), %xmm1
	vandpd	.Labsmask(%rip), %xmm1, %xmm1	# |A[i*n+k]|
	vucomisd %xmm0, %xmm1			# compare against maxabs
	jbe	.Lsearch_next			# skip on <, =, or NaN
	movq	%r8, %rax			# p = i
	vmovaps	%xmm1, %xmm0			# maxabs = |A[i*n+k]|
.Lsearch_next:
	addq	%r10, %r9
	incq	%r8
	cmpq	%r8, %r12
	jg	.Lsearch

.Lsearch_done:
	movq	%rax, (%r14,%rbx,8)		# ipiv[k] = p

	# ---- test A[p*n+k] != 0.0 (NaN counts as nonzero, per C) ----
	movq	%rax, %r9
	imulq	%r12, %r9
	addq	%rbx, %r9
	vmovsd	(%r13,%r9,8), %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vucomisd %xmm2, %xmm1
	jp	.Lpivot_ok
	jne	.Lpivot_ok

	# pivot is zero: if (!info) info = k+1
	testq	%r15, %r15
	jnz	.Lupdate
	leaq	1(%rbx), %r15
	jmp	.Lupdate

.Lpivot_ok:
	cmpq	%rbx, %rax
	je	.Lscale

	# ---- swap rows k and p (all n columns) ----
	movq	%rax, %r11
	imulq	%r12, %r11
	leaq	(%r13,%r11,8), %r11		# &A[p*n]
	xorl	%r8d, %r8d			# j = 0
	movq	%r12, %r9
	andq	$-4, %r9			# n & ~3
.Lswap_vec:
	cmpq	%r8, %r9
	jle	.Lswap_tail
	vmovupd	(%rcx,%r8,8), %ymm0
	vmovupd	(%r11,%r8,8), %ymm1
	vmovupd	%ymm1, (%rcx,%r8,8)
	vmovupd	%ymm0, (%r11,%r8,8)
	addq	$4, %r8
	jmp	.Lswap_vec
.Lswap_tail:
	cmpq	%r8, %r12
	jle	.Lscale				# exit when j >= n
	vmovsd	(%rcx,%r8,8), %xmm0
	vmovsd	(%r11,%r8,8), %xmm1
	vmovsd	%xmm1, (%rcx,%r8,8)
	vmovsd	%xmm0, (%r11,%r8,8)
	incq	%r8
	jmp	.Lswap_tail

.Lscale:
	# ---- A[i*n+k] /= A[k*n+k] for i = k+1..n-1 ----
	leaq	1(%rbx), %r8
	cmpq	%r8, %r12
	jle	.Lupdate
	vmovsd	(%rcx,%rbx,8), %xmm2		# pivot A[k*n+k]
	movq	%r8, %r9
	imulq	%r12, %r9
	addq	%rbx, %r9
	leaq	(%r13,%r9,8), %r9		# &A[i*n+k], i = k+1
	movq	%r12, %r10
	shlq	$3, %r10
.Lscale_loop:
	vmovsd	(%r9), %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)
	addq	%r10, %r9
	incq	%r8
	cmpq	%r8, %r12
	jg	.Lscale_loop

.Lupdate:
	# ---- A[i,j] -= A[i,k]*A[k,j] for i,j = k+1..n-1 ----
	leaq	1(%rbx), %r8
	cmpq	%r8, %r12
	jle	.Lnext_k
	leaq	8(%rcx,%rbx,8), %rdi		# &A[k*n + k+1]
.Lupdate_i:
	movq	%r8, %r9
	imulq	%r12, %r9
	addq	%rbx, %r9			# i*n + k
	vbroadcastsd (%r13,%r9,8), %ymm0	# d = A[i*n+k]
	leaq	8(%r13,%r9,8), %rsi		# &A[i*n + k+1]
	xorl	%r10d, %r10d			# j - (k+1)
	movq	%r12, %r11
	subq	%rbx, %r11
	decq	%r11				# count = n - k - 1
	movq	%r11, %rdx
	andq	$-4, %rdx			# count & ~3
.Lupdate_vec:
	cmpq	%r10, %rdx
	jle	.Lupdate_tail
	vmovupd	(%rdi,%r10,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm2
	vmovupd	(%rsi,%r10,8), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rsi,%r10,8)
	addq	$4, %r10
	jmp	.Lupdate_vec
.Lupdate_tail:
	cmpq	%r10, %r11
	jle	.Lupdate_i_next			# exit when offset >= count
	vmovsd	(%rdi,%r10,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm2
	vmovsd	(%rsi,%r10,8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rsi,%r10,8)
	incq	%r10
	jmp	.Lupdate_tail
.Lupdate_i_next:
	incq	%r8
	cmpq	%r8, %r12
	jg	.Lupdate_i

.Lnext_k:
	incq	%rbx
	cmpq	%rbx, %r12
	jg	.Lk_loop

.Ldone:
	movq	%r15, %rax			# return info
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lu, .-lu

	.section .rodata
	.align 16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
