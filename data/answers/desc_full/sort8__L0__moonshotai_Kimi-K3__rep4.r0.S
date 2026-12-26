# void sort8(long n, long *a)
#
# Sorts each consecutive block of 8 longs in place using the fixed
# 19-comparator sorting network.  n is a positive multiple of 8.
#
#   rdi = n
#   rsi = a
#
# System V AMD64 ABI.  No other functions are called.

	.text
	.globl	sort8
	.type	sort8, @function

# Branchless compare-exchange:
#   r1 <- min(r1, r2),  r2 <- max(r1, r2)      (signed 64-bit)
# Equivalent to:  if (r1 > r2) swap(r1, r2).   Clobbers %rax.
.macro CE r1, r2
	movq	\r1, %rax
	cmpq	\r2, \r1
	cmovg	\r2, \r1
	cmovg	%rax, \r2
.endm

sort8:
	pushq	%rbx
	pushq	%rbp
	leaq	(%rsi,%rdi,8), %rdi	# rdi = one-past-the-last element
	cmpq	%rsi, %rdi
	jbe	.Ldone

.Lblock:
	# ---- load the 8 elements of this block ----
	movq	0(%rsi),  %r8		# v0
	movq	8(%rsi),  %r9		# v1
	movq	16(%rsi), %r10		# v2
	movq	24(%rsi), %r11		# v3
	movq	32(%rsi), %rbx		# v4
	movq	40(%rsi), %rbp		# v5
	movq	48(%rsi), %rcx		# v6
	movq	56(%rsi), %rdx		# v7

	# ---- sorting network: NET[19][2] ----
	CE	%r8,  %r9		# {0,1}
	CE	%r10, %r11		# {2,3}
	CE	%rbx, %rbp		# {4,5}
	CE	%rcx, %rdx		# {6,7}
	CE	%r8,  %r10		# {0,2}
	CE	%r9,  %r11		# {1,3}
	CE	%rbx, %rcx		# {4,6}
	CE	%rbp, %rdx		# {5,7}
	CE	%r9,  %r10		# {1,2}
	CE	%rbp, %rcx		# {5,6}
	CE	%r8,  %rbx		# {0,4}
	CE	%r11, %rdx		# {3,7}
	CE	%r9,  %rbp		# {1,5}
	CE	%r10, %rcx		# {2,6}
	CE	%r9,  %rbx		# {1,4}
	CE	%r11, %rcx		# {3,6}
	CE	%r10, %rbx		# {2,4}
	CE	%r11, %rbp		# {3,5}
	CE	%r11, %rbx		# {3,4}

	# ---- store the sorted block ----
	movq	%r8,  0(%rsi)
	movq	%r9,  8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%rbx, 32(%rsi)
	movq	%rbp, 40(%rsi)
	movq	%rcx, 48(%rsi)
	movq	%rdx, 56(%rsi)

	# ---- advance to next block of 8 ----
	addq	$64, %rsi
	cmpq	%rsi, %rdi
	ja	.Lblock

.Ldone:
	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
