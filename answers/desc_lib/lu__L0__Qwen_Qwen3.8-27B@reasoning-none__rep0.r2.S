	.text
	.globl lu
	.type lu, @function

lu:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	movq	%rdi, %r12	# r12 = n
	movq	%rsi, %r13	# r13 = A
	movq	%rdx, %r14	# r14 = ipiv
	movq	$0, %rax	# info = 0
	movq	$0, %rcx	# k = 0

.lu_outer:
	cmpq	%r12, %rcx
	jge	.lu_done

	# Find pivot: p = k
	movq	%rcx, %r15	# p = k

	# i starts at k+1
	leaq	(%rcx, $1), %r11	# r11 = k+1 (i)
	movq	%r12, %r10		# r10 = n

.lu_find_pivot:
	cmpq	%r10, %r11
	jge	.lu_found_pivot

	# Compute address of A[i*n+k]
	movq	%r11, %r8		# r8 = i
	imulq	%r12, %r8		# r8 = i*n
	addq	%rcx, %r8		# r8 = i*n + k
	salq	$3, %r8		# r8 = byte offset
	addq	%r13, %r8		# r8 = &A[i*n+k]

	# Compute address of A[p*n+k]
	movq	%r15, %r9		# r9 = p
	imulq	%r12, %r9		# r9 = p*n
	addq	%rcx, %r9		# r9 = p*n + k
	salq	$3, %r9		# r9 = byte offset
	addq	%r13, %r9		# r9 = &A[p*n+k]

	# Load values
	movsd	(%r8), %xmm0	# xmm0 = A[i*n+k]
	movsd	(%r9), %xmm1	# xmm1 = A[p*n+k]

	# Compute fabs by clearing sign bit
	movsd	.lu_fabs_mask(%rip), %xmm2
	andpd	%xmm2, %xmm0	# xmm0 = fabs(A[i*n+k])
	movsd	.lu_fabs_mask(%rip), %xmm3
	andpd	%xmm3, %xmm1	# xmm1 = fabs(A[p*n+k])

	# Compare: if fabs(A[i*n+k]) > fabs(A[p*n+k]), update p
	ucomisd	%xmm1, %xmm0
	jb	.lu_pivot_continue	# if fabs(A[i]) < fabs(A[p]), don't update
	je	.lu_pivot_continue	# if equal, don't update
	jp	.lu_pivot_continue	# if unordered (NaN), don't update

.lu_update_pivot:
	movq	%r11, %r15	# p = i

.lu_pivot_continue:
	incq	%r11
	cmpq	%r10, %r11
	jl	.lu_find_pivot
	jmp	.lu_found_pivot

.lu_found_pivot:
	# ipiv[k] = p
	leaq	(%r14, %rcx, 8), %r8
	movq	%r15, (%r8)

	# Check if A[p*n+k] == 0.0
	movq	%r15, %r8
	imulq	%r12, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm0
	ucomisd	%xmm0, %xmm0	# check for NaN
	jp	.lu_sing			# if NaN, treat as singular

	# Check if zero
	xorpd	%xmm1, %xmm1	# xmm1 = 0.0
	ucomisd	%xmm1, %xmm0	# compare 0.0 with A[p*n+k]
	jp	.lu_sing			# if unordered (shouldn't happen since we checked NaN)
	je	.lu_sing			# if equal to 0

	# Non-zero pivot
	# If p != k, swap rows k and p
	cmpq	%rcx, %r15
	je	.lu_no_swap

	# Compute base addresses for rows k and p
	movq	%rcx, %r8
	imulq	%r12, %r8
	salq	$3, %r8
	addq	%r13, %r8		# r8 = &A[k*n]

	movq	%r15, %r9
	imulq	%r12, %r9
	salq	$3, %r9
	addq	%r13, %r9		# r9 = &A[p*n]

	movq	$0, %r10		# j = 0

.lu_swap_loop:
	cmpq	%r12, %r10
	jge	.lu_swap_done

	movsd	(%r8, %r10, 8), %xmm0
	movsd	(%r9, %r10, 8), %xmm1
	movsd	%xmm0, (%r9, %r10, 8)
	movsd	%xmm1, (%r8, %r10, 8)
	incq	%r10
	jmp	.lu_swap_loop

.lu_swap_done:
.lu_no_swap:
	# Load A[k*n+k]
	movq	%rcx, %r8
	imulq	%r12, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm0	# xmm0 = A[k*n+k] (divisor)

	# Divide rows below: for i = k+1 to n-1: A[i*n+k] /= A[k*n+k]
	leaq	(%rcx, $1), %r11	# i = k+1

.lu_divide_loop:
	cmpq	%r12, %r11
	jge	.lu_divide_done

	movq	%r11, %r8
	imulq	%r12, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	incq	%r11
	jmp	.lu_divide_loop

.lu_divide_done:
	# Row update: for i = k+1 to n-1, for j = k+1 to n-1:
	#   A[i*n+j] -= A[i*n+k] * A[k*n+j]
	leaq	(%rcx, $1), %r11	# i = k+1

.lu_row_update_outer:
	cmpq	%r12, %r11
	jge	.lu_row_update_done

	# Load A[i*n+k]
	movq	%r11, %r8
	imulq	%r12, %r8
	addq	%rcx, %r8
	salq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm1	# xmm1 = A[i*n+k]

	leaq	(%rcx, $1), %r9	# j = k+1

.lu_row_update_inner:
	cmpq	%r12, %r9
	jge	.lu_row_update_next_i

	# Load A[k*n+j]
	movq	%rcx, %r8
	imulq	%r12, %r8
	addq	%r9, %r8
	salq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm0	# xmm0 = A[k*n+j]

	# Load A[i*n+j]
	movq	%r11, %r8
	imulq	%r12, %r8
	addq	%r9, %r8
	salq	$3, %r8
	addq	%r13, %r8
	movsd	(%r8), %xmm2	# xmm2 = A[i*n+j]

	# A[i*n+j] -= A[i*n+k] * A[k*n+j]
	mulsd	%xmm0, %xmm1	# xmm1 = A[i*n+k] * A[k*n+j]
	subsd	%xmm1, %xmm2	# xmm2 -= product
	movsd	%xmm2, (%r8)	# A[i*n+j] = xmm2

	incq	%r9
	jmp	.lu_row_update_inner

.lu_row_update_next_i:
	incq	%r11
	jmp	.lu_row_update_outer

.lu_row_update_done:
	incq	%rcx
	jmp	.lu_outer

.lu_sing:
	# If info == 0, set info = k + 1
	testq	%rax, %rax
	jne	.lu_skip_info_set
	movq	%rcx, %rax
	incq	%rax			# info = k + 1
.lu_skip_info_set:
	incq	%rcx
	jmp	.lu_outer

.lu_done:
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size lu, .-lu

	.rodata
	.align 8
.lu_fabs_mask:
	.quad	0x7FFFFFFFFFFFFFFF
