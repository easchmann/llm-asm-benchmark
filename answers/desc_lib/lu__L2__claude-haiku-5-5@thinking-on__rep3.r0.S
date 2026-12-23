# lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major A, 0-based ipiv.
# Scalar SSE2 code. Uses only rbx, rbp, r12-r15 (saved) and caller-saved registers.
# Returns 0, or k+1 for the first step k whose pivot column is entirely zero.

	.text
	.globl	lu
	.type	lu, @function

lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = ipiv
	xorl	%r15d, %r15d		# r15 = return value (0 = no zero pivot yet)
	xorl	%ebx, %ebx		# rbx = k

.Lk_loop:
	cmpq	%r12, %rbx
	jge	.Ldone

	# rax = index of (k,k) = k*n + k
	movq	%rbx, %rax
	imulq	%r12, %rax
	addq	%rbx, %rax

	# pivot search: p = k, best = |A[k][k]|
	movq	%rbx, %rbp
	movsd	(%r13,%rax,8), %xmm0
	andpd	.Labsmask(%rip), %xmm0
	leaq	1(%rbx), %r8		# i = k+1
	leaq	(%rax,%r12), %r9	# index of (k+1,k)

.Lsearch:
	cmpq	%r12, %r8
	jge	.Lsearch_done
	movsd	(%r13,%r9,8), %xmm1
	andpd	.Labsmask(%rip), %xmm1
	ucomisd	%xmm0, %xmm1
	jbe	.Lsearch_next		# only strictly larger replaces (keeps smallest index)
	movapd	%xmm1, %xmm0
	movq	%r8, %rbp
.Lsearch_next:
	addq	%r12, %r9
	incq	%r8
	jmp	.Lsearch

.Lsearch_done:
	movq	%rbp, (%r14,%rbx,8)	# ipiv[k] = p

	# r10 = k*n (row k offset)
	movq	%rbx, %r10
	imulq	%r12, %r10

	# swap rows k and p if different
	cmpq	%rbx, %rbp
	je	.Lnoswap
	movq	%rbp, %r11
	imulq	%r12, %r11		# r11 = p*n
	xorl	%ecx, %ecx
.Lswap:
	cmpq	%r12, %rcx
	jge	.Lnoswap
	leaq	(%r10,%rcx), %rdx
	leaq	(%r11,%rcx), %rsi
	movsd	(%r13,%rdx,8), %xmm1
	movsd	(%r13,%rsi,8), %xmm2
	movsd	%xmm2, (%r13,%rdx,8)
	movsd	%xmm1, (%r13,%rsi,8)
	incq	%rcx
	jmp	.Lswap

.Lnoswap:
	# pivot value = A[k][k] (signed) in xmm3
	leaq	(%r10,%rbx), %rax
	movsd	(%r13,%rax,8), %xmm3
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm3
	jp	.Lnz			# unordered (NaN): treat as nonzero
	jne	.Lnz

	# zero pivot: no elimination; record first occurrence
	testq	%r15, %r15
	jnz	.Lnext_k
	leaq	1(%rbx), %r15
	jmp	.Lnext_k

.Lnz:
	leaq	1(%rbx), %r8		# i = k+1
	leaq	(%r10,%r12), %r9	# r9 = i*n (row offset of row i)

.Lelim_i:
	cmpq	%r12, %r8
	jge	.Lnext_k
	leaq	(%r9,%rbx), %rax	# index of (i,k)
	movsd	(%r13,%rax,8), %xmm4
	divsd	%xmm3, %xmm4		# l = A[i][k] / pivot
	movsd	%xmm4, (%r13,%rax,8)

	leaq	1(%rbx), %rcx		# j = k+1
.Lupd_j:
	cmpq	%r12, %rcx
	jge	.Lupd_done
	leaq	(%r10,%rcx), %rdx	# index of (k,j)
	movsd	(%r13,%rdx,8), %xmm5
	mulsd	%xmm4, %xmm5		# l * A[k][j]
	leaq	(%r9,%rcx), %rdx	# index of (i,j)
	movsd	(%r13,%rdx,8), %xmm6
	subsd	%xmm5, %xmm6
	movsd	%xmm6, (%r13,%rdx,8)
	incq	%rcx
	jmp	.Lupd_j

.Lupd_done:
	addq	%r12, %r9
	incq	%r8
	jmp	.Lelim_i

.Lnext_k:
	incq	%rbx
	jmp	.Lk_loop

.Ldone:
	movq	%r15, %rax

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lu, .-lu

	.section	.rodata
	.p2align 4
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
