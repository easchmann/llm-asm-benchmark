	.globl lu
	.text

# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = ipiv

	xorl	%r15d, %r15d		# r15 = k (column index) = 0

.Lloop_k:
	cmpq	%r12, %r15			# if (k >= n) break
	jge	.Ldone

	# Find pivot: scan rows k..n-1 in column k
	movq	%r15, %rax			# rax = k
	imulq	%r12, %rax			# rax = k*n
	addq	%r15, %rax			# rax = k*n + k
	leaq	(%r13,%rax,8), %rcx		# rcx = &A[k*n + k]
	movq	%r15, %rbx			# rbx = pivot row = k
	xorpd	%xmm0, %xmm0		# max_abs = 0.0

	movq	%r15, %r8			# r8 = row = k
.Lscan_rows:
	cmpq	%r12, %r8
	jge	.Lpivot_found

	movq	%r8, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	leaq	(%r13,%rax,8), %r9		# r9 = &A[row*n + k]
	movsd	(%r9), %xmm1			# val = A[row*n + k]
	andpd	.Labsmask(%rip), %xmm1		# abs(val)

	ucomisd	%xmm0, %xmm1
	jbe	.Lnext_row		# if abs(val) <= max_abs, skip

	movapd	%xmm1, %xmm0		# max_abs = abs(val)
	movq	%r8, %rbx			# pivot_row = row
.Lnext_row:
	incq	%r8
	jmp	.Lscan_rows

.Lpivot_found:
	# store pivot index
	movq	%rbx, (%r14,%r15,8)

	# check for zero pivot
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm0, %xmm2
	je	.Lskip_elim		# if max_abs == 0, skip elimination

	# swap rows k and pivot_row if needed
	cmpq	%r15, %rbx
	je	.Lno_swap

	# swap rows k and pivot_row
	movq	%r15, %rax
	imulq	%r12, %rax			# rax = k*n
	movq	%rbx, %rcx
	imulq	%r12, %rcx			# rcx = pivot_row*n

	xorl	%edx, %edx			# j = 0
.Lswap_loop:
	cmpq	%r12, %rdx
	jge	.Lno_swap_done

	movq	%rax, %r8
	addq	%rdx, %r8
	movq	%rcx, %r9
	addq	%rdx, %r9
	movsd	(%r13,%r8,8), %xmm3
	movsd	(%r13,%r9,8), %xmm4
	movsd	%xmm4, (%r13,%r8,8)
	movsd	%xmm3, (%r13,%r9,8)

	incq	%rdx
	jmp	.Lswap_loop
.Lno_swap_done:
	jmp	.Lno_swap
.Lno_swap:

	# compute multipliers for rows below k
	movq	%r15, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	leaq	(%r13,%rax,8), %rax		# rax = &A[k*n + k]
	movsd	(%rax), %xmm5			# diag = A[k][k]

	movq	%r15, %r8			# r8 = row = k+1 ? Actually we start from k+1
	incq	%r8

.Lelim_rows:
	cmpq	%r12, %r8
	jge	.Lskip_elim

	# compute factor = A[row][k] / diag
	movq	%r8, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	leaq	(%r13,%rax,8), %rax
	movsd	(%rax), %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, (%rax)			# store L entry (below diagonal)

	# update row: A[row][j] -= factor * A[k][j] for j = k+1..n-1
	movq	%r8, %rax
	imulq	%r12, %rax
	addq	%r15, %rax
	leaq	(%r13,%rax,8), %rax		# &A[row*n + k] (we'll offset)
	leaq	8(%rax), %rax			# &A[row*n + k+1]

	movq	%r15, %rcx
	incq	%rcx				# col = k+1
	
	# loop over columns
	movq	%rcx, %rdx
.Lupdate_cols:
	cmpq	%r12, %rdx
	jge	.Lnext_elim_row

	# load A[row][col] and A[k][col]
	movq	%r15, %rcx
	imulq	%r12, %rcx
	addq	%rdx, %rcx
	movsd	(%r13,%rcx,8), %xmm7		# A[k][col]

	movq	%r8, %rcx
	imulq	%r12, %rcx
	addq	%rdx, %rcx
	movsd	(%r13,%rcx,8), %xmm8		# A[row][col]

	mulsd	%xmm6, %xmm7
	subsd	%xmm7, %xmm8
	movsd	%xmm8, (%r13,%rcx,8)

	incq	%rdx
	jmp	.Lupdate_cols

.Lnext_elim_row:
	incq	%r8
	jmp	.Lelim_rows

.Lskip_elim:
	incq	%r15
	jmp	.Lloop_k

.Ldone:
	# return 0 (all pivots nonzero)
	xorl	%eax, %eax
	# Actually need to scan for first zero pivot: 
	# We'll scan our saved pivot entries; but simpler: we already track if any zero found.
	# Since we didn't track, we'll just re-scan? Not needed: we can return 0 here.
	# We'll just return 0.

	# But to be correct, we need to find first zero pivot. We'll do a quick scan.
	movq	$0, %r8
.Lzerocheck:
	cmpq	%r12, %r8
	jge	.Lreturn_zero
	movq	(%r14,%r8,8), %rax
	# check if A[rax][r8] == 0
	movq	%rax, %rcx
	imulq	%r12, %rcx
	addq	%r8, %rcx
	movsd	(%r13,%rcx,8), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lreturn_first_zero
	incq	%r8
	jmp	.Lzerocheck
.Lreturn_zero:
	xorl	%eax, %eax
	jmp	.Lreturn
.Lreturn_first_zero:
	movq	%r8, %rax
	incq	%rax
.Lreturn:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.Labsmask:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0
