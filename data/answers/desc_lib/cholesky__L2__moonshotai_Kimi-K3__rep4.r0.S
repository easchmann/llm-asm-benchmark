	.text
	.globl	cholesky
	.type	cholesky, @function

# long cholesky(long n, double *A)
#
#     rdi = n
#     rsi = A
#
# Registers used in the implementation:
#     r8  = n
#     r9  = &A[i * n]       (base of row i)
#     r10 = i
#     r11 = j
#     rdi = &A[j * n]       (base of row j)
#     rcx = n * 8           (row stride in bytes)
#     rax = k

cholesky:
	movq	%rdi, %r8
	movq	%rsi, %r9
	movq	%rdi, %rcx
	shlq	$3, %rcx

	xorl	%r10d, %r10d

.Louter_loop:
	cmpq	%r8, %r10
	jge	.Lsuccess

	xorl	%r11d, %r11d
	movq	%rsi, %rdi

.Linner_loop:
	cmpq	%r10, %r11
	jg	.Lnext_i

	# xmm0 = A[i,j]
	movsd	(%r9,%r11,8), %xmm0

	# xmm0 -= sum_{k=0}^{j-1} A[i,k] * A[j,k]
	xorl	%eax, %eax

.Ldot_loop:
	cmpq	%r11, %rax
	jge	.Ldot_done

	movsd	(%r9,%rax,8), %xmm1
	mulsd	(%rdi,%rax,8), %xmm1
	subsd	%xmm1, %xmm0

	incq	%rax
	jmp	.Ldot_loop

.Ldot_done:
	cmpq	%r10, %r11
	jne	.Loff_diagonal

	# Diagonal element: fail unless the remainder is positive.
	# ucomisd also treats a NaN remainder as a failure.
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lfailure

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r9,%r11,8)
	jmp	.Ladvance_j

.Loff_diagonal:
	# A[i,j] /= A[j,j]
	movsd	(%rdi,%r11,8), %xmm2
	divsd	%xmm2, %xmm0
	movsd	%xmm0, (%r9,%r11,8)

.Ladvance_j:
	addq	%rcx, %rdi
	incq	%r11
	jmp	.Linner_loop

.Lnext_i:
	addq	%rcx, %r9
	incq	%r10
	jmp	.Louter_loop

.Lfailure:
	leaq	1(%r10), %rax
	ret

.Lsuccess:
	xorl	%eax, %eax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
