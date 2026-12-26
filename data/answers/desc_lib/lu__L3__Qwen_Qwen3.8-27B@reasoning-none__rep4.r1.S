	.text
	.globl	lu
	.type	lu, @function
lu:
	# save registers we will clobber
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8

	movq	%rdi, %r11		# n
	movq	%rsi, %r12		# A
	movq	%rdx, %r13		# ipiv

	movq	$0, %r14		# first_zero_col (0 means none yet)
	movq	$0, %rbx		# k

	cmpq	$1, %r11
	jb	.L1_done

.L1_nextk:
	# Compute base of row k: &A[k*n]
	movq	%rbx, %rax
	imulq	%r11, %rax
	leaq	(%r12, %rax, 1), %r15   # r15 = &A[k][0]

	# Find pivot: max |A[i][k]| for i in k..n-1
	movq	$0, %r9             # offset i - k (0 initially)
	movq	%rbx, %r8          # i = k
	movsd	(%r15, %r8, 8), %xmm0   # A[k][k]
	# |A[k][k]|
	pxor	%xmm1, %xmm1
	addpd	%xmm0, %xmm1          # xmm1 = |A[k][k]|
	movapd	%xmm1, %xmm2         # xmm2 = current max_abs
	movq	$0, %rcx             # pivot_offset = 0 (row k)
	movq	$1, %rdx             # j = 1

	movq	%r11, %rax
	subq	%rbx, %rax            # num_rows = n - k

	# if num_rows <= 1, no more to check
	cmpq	$1, %rax
	jae	.L1_check_numrows_done

.L1_piv_loop:
	# current i = k + rdx, offset = rdx
	movq	%rdx, %rax
	addq	%rbx, %rax            # i = k + rdx
	movq	%rax, %rax
	imulq	%r11, %rax
	leaq	(%r12, %rax, 1), %rsi  # &A[i][0]
	# &A[i][k] = &A[i][0] + k*8
	leaq	(%rsi, %rbx, 8), %rsi
	movsd	(%rsi), %xmm3          # A[i][k]
	# |A[i][k]|
	pxor	%xmm4, %xmm4
	addpd	%xmm3, %xmm4          # xmm4 = |A[i][k]|
	# compare xmm4 > xmm2
	ucomisd	%xmm2, %xmm4
	jbe	.L1_piv_loop_next
	# new max
	movapd	%xmm4, %xmm2
	movq	%rdx, %rcx             # pivot_offset = rdx
.L1_piv_loop_next:
	addq	$1, %rdx
	cmpq	%rax, %rdx
	jb	.L1_piv_loop
.L1_check_numrows_done:

	# store ipiv[k] = k + rcx
	movq	%rcx, %rax
	addq	%rbx, %rax
	movq	%rax, (%r13, %rbx, 8)

	# check if max is zero
	pxor	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	jbe	.L1_piv_nonzero

	# max is zero -> this column is singular
	movq	%rbx, %rax
	addq	$1, %rax
	# return k+1
	jmp	.L1_return_singular

.L1_piv_nonzero:
	# If pivot_offset != 0, swap rows k and k+rcx
	cmpq	$0, %rcx
	je	.L1_no_swap

	movq	%rcx, %rax
	addq	%rbx, %rax            # p = k + rcx
	# row k = r15
	# row p = &A[p*n]
	movq	%rax, %rax
	imulq	%r11, %rax
	leaq	(%r12, %rax, 1), %rsi   # &A[p][0]

	# swap n doubles
	movq	%r11, %rcx
	movq	%r15, %rdx             # src1 = row k
	movq	%rsi, %r8              # src2 = row p

.L1_swap_loop:
	movsd	(%rdx), %xmm4
	movsd	(%r8), %xmm5
	movsd	%xmm4, (%r8)
	movsd	%xmm5, (%rdx)
	addq	$8, %rdx
	addq	$8, %r8
	subq	$1, %rcx
	jne	.L1_swap_loop

.L1_no_swap:
	# pivot is A[k][k] = &A[k*n + k]
	# r15 = &A[k][0], so &A[k][k] = r15 + k*8
	leaq	(%r15, %rbx, 8), %r8
	movsd	(%r8), %xmm0           # pivot value

	# elimination for i = k+1..n-1
	movq	%rbx, %rcx
	addq	$1, %rcx                # i = k+1

	movq	%r11, %rax
	cmpq	%rcx, %rax
	jae	.L1_elim_nextk

.L1_elim_i_loop:
	# i = rcx
	# &A[i][0] = A + i*n
	movq	%rcx, %rax
	imulq	%r11, %rax
	leaq	(%r12, %rax, 1), %r9    # &A[i][0]
	# &A[i][k] = r9 + k*8
	leaq	(%r9, %rbx, 8), %r10
	# &A[i][k+1] = r9 + (k+1)*8 = r10 + 8
	movsd	(%r10), %xmm1          # A[i][k]
	# divide by pivot
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%r10)          # store L[i][k]

	# now for j = k+1..n-1: A[i][j] -= A[i][k] * A[k][j]
	# &A[k][j] = r15 + j*8, &A[i][j] = r9 + j*8
	# j starts at k+1
	movq	%rbx, %rdx
	addq	$1, %rdx

	cmpq	%r11, %rdx
	jae	.L1_elim_next_i

.L1_elim_j_loop:
	# &A[k][j]
	leaq	(%r15, %rdx, 8), %rax
	movsd	(%rax), %xmm2          # A[k][j]
	mulsd	%xmm1, %xmm2           # factor * A[k][j]
	# &A[i][j]
	leaq	(%r9, %rdx, 8), %rax
	movsd	(%rax), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%rax)
	addq	$1, %rdx
	cmpq	%r11, %rdx
	jb	.L1_elim_j_loop

.L1_elim_next_i:
	addq	$1, %rcx
	cmpq	%r11, %rcx
	jb	.L1_elim_i_loop

.L1_elim_nextk:
	addq	$1, %rbx
	cmpq	%r11, %rbx
	jb	.L1_nextk

.L1_done:
	movq	$0, %rax
	jmp	.L1_return

.L1_return_singular:
	# rax already set to k+1

.L1_return:
	# restore registers
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
