	.text
	.globl	lu
	.type	lu, @function
lu:
	movq	%rdi, %r11		# n
	movq	%rsi, %r12		# A
	movq	%rdx, %r13		# ipiv
	movq	$0, %r14		# first zero pivot col
	movq	$0, %rbx		# k
	cmpq	$1, %r11
	jb	L2_done
L1_nextk:
	# A_k = &A[k*n]
	movq	%rbx, %rax
	imulq	%r11, %rax
	leaq	(%r12,%rax), %r14	# A_k
	movsd	(%r14), %xmm1		# A[k][k]
	cvtsd2siq	%xmm1, %r15		# as integer for zero test
	cmpq	$0, %r15
	jne	L1_pivok			# nonzero diagonal, no zero-pivot here
	# A_k is 0; search for largest |A[i][k]| in rows k..n-1
	leaq	(%r14,8), %rsi		# &A[k+1][k]
	movsd	(%rsi), %xmm2
	pxor	%xmm3, %xmm3
	movapd	%xmm3, %xmm3
	addpd	%xmm2, %xmm3		# |A[k+1][k]|
	movq	$1, %rcx
	movq	%r15, %rbx		# maxval = A[k][k] = 0
	jmp	L1_pick_loop
L1_pivok:
	# search for largest |A[i][k]| in rows k..n-1
	leaq	(%r14,8), %rsi		# &A[k+1][k]
	movsd	(%rsi), %xmm2
	pxor	%xmm3, %xmm3
	movapd	%xmm3, %xmm3
	addpd	%xmm2, %xmm3		# |A[k+1][k]|
	movsd	(%r14), %xmm0		# maxval = |A[k][k]|
	movq	$0, %rcx			# maxidx = 0
L1_pick_loop:
	movq	%r14, %rax
	movq	%rcx, %rdx
	addq	%rbx, %rdx
	imulq	%r11, %rdx
	leaq	(%r12,%rdx), %rdi	# &A[k+rcx][k]
	movsd	(%rdi), %xmm4
	pxor	%xmm5, %xmm5
	addpd	%xmm4, %xmm5		# |A[i][k]|
	# xmm4 = A[i][k], compare |xmm4| > |maxval|?
	ucomisd	%xmm0, %xmm5
	jbe	L1_pick_next
	# new max
	movapd	%xmm0, %xmm5
	movq	%rcx, %r15		# maxidx = i-k
	movapd	%xmm5, %xmm0	# update maxval
L1_pick_next:
	addq	$1, %rcx
	movq	%r11, %rax
	subq	%rbx, %rax
	subq	$1, %rax
	cmpq	%rcx, %rax
	jb	L1_pick_end
	jmp	L1_pick_loop
L1_pick_end:
	# r15 = maxidx (0..n-k-1), xmm0 = |A[k+r15][k]|
	# store ipiv[k] = k + r15
	movq	%r15, %rax
	addq	%rbx, %rax
	movq	%rax, (%r13, %rbx, 8)
	# if maxval == 0, set first zero and return 0
	ucomisd	%xmm0, %xmm3
	jbe	L1_skip_div		# |max| == 0 -> skip
	# swap rows k and k+r15 over full length n
	movq	%rbx, %rax
	imulq	%r11, %rax
	leaq	(%r12,%rax), %r14	# row k
	movq	%r15, %rax
	addq	%rbx, %rax
	imulq	%r11, %rax
	leaq	(%r12,%rax), %rsi	# row p
	movq	%r11, %rax
L1_swap_loop:
	movsd	(%r14), %xmm6
	movsd	(%rsi), %xmm7
	movsd	%xmm6, (%rsi)
	movsd	%xmm7, (%r14)
	addq	$8, %r14
	addq	$8, %rsi
	subq	$1, %rax
	jne	L1_swap_loop
L1_skip_div:
	# if maxval == 0, return k+1
	# check if we already set
	cmpq	$0, %r14
	je	L1_check_zero_done
	# we are in skip_div path: maxval was 0
	movq	%rbx, %r14
	addq	$1, %r14
	movq	%r14, %rax
	ret
L1_check_zero_done:
	# r14 is not 0? Actually in pivok path r14 was set to &A[k][k] before
	# We need to check if maxval==0 even in pivok path. But if A[k][k]!=0, maxval!=0.
	# In pivok path, maxval is |A[k+r15][k]| which could be 0 only if all are 0,
	# but we know A[k][k]!=0 so maxval!=0. So we can proceed with elimination.
	# Elimination: for i = k+1..n-1
	# A[i][k] /= A[k][k]  (store quotient)
	# for j = k+1..n-1: A[i][j] -= A[i][k] * A[k][j]
	movsd	(%r14), %xmm0		# pivot = A[k][k] (after swap, this is at A_k)
	# Actually after swap, A[k][k] is the pivot value
	movq	%rbx, %rax
	addq	$1, %rax
	cmpq	%r11, %rax
	jae	L1_next_k
L1_elim_i:
	# i = rax
	movq	%rax, %r8
	movq	%r11, %r9
	imulq	%r9, %r8
	leaq	(%r12,%r8), %rsi	# &A[i][0]
	movq	%rbx, %r8
	addq	%r8, %r8		# offset for column k
	addq	%r8, %r8
	addq	%r8, %r8
	addq	%r8, %r8
	addq	%r8, %r8
	addq	%r8, %r8
	addq	%r8, %r8
	addq	%r8, %r8
	addq	%r8, %r8
	# Actually simpler: A[i][k] = A + i*n + k
	movq	%rax, %r8
	imulq	%r11, %r8
	leaq	(%r8, %rbx), %r9
	salq	$3, %r9
	leaq	(%r12, %r9), %r10	# &A[i][k]
	movsd	(%r10), %xmm1		# A[i][k]
	divsd	%xmm0, %xmm1		# A[i][k] /= pivot
	movsd	%xmm1, (%r10)		# store quotient
	# for j = k+1..n-1: A[i][j] -= A[i][k] * A[k][j]
	movq	%rbx, %r8
	addq	$1, %r8
	cmpq	%r11, %r8
	jae	L1_elim_next_i
L1_elim_j:
	# j = r8
	movq	%r8, %r9
	imulq	%r11, %r9
	addq	%rbx, %r9		# offset k*n + j? No, we need A[k][j] and A[i][j]
	# A[k][j] = A + k*n + j
	movq	%rbx, %r15
	imulq	%r11, %r15
	addq	%r8, %r15
	salq	$3, %r15
	leaq	(%r12, %r15), %rax	# &A[k][j]
	movsd	(%rax), %xmm2		# A[k][j]
	mulsd	%xmm1, %xmm2		# A[i][k] * A[k][j]
	# A[i][j] = A + i*n + j
	movq	%rax, %r9
	movq	%r8, %r15
	addq	%r9, %r15
	salq	$3, %r15
	leaq	(%r12, %r15), %rax	# &A[i][j]
	movsd	(%rax), %xmm3
	subsd	%xmm2, %xmm3
	movsd	%xmm3, (%rax)
	addq	$1, %r8
	cmpq	%r11, %r8
	jb	L1_elim_j
L1_elim_next_i:
	addq	$1, %rax
	cmpq	%r11, %rax
	jb	L1_elim_i
L1_next_k:
	addq	$1, %rbx
	cmpq	%r11, %rbx
	jb	L1_nextk
L2_done:
	cmpq	$0, %r14
	je	L2_ret_zero
	movq	%r14, %rax
	ret
L2_ret_zero:
	movq	$0, %rax
	ret
	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
