	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# For each row i:
#   x1[i] += sum_j A[i][j] * y_1[j]
#   x2[j] += A[i][j] * y_2[i]           (for all j)
# A is traversed once; both updates are fused in the same pass.
# The inner loop is SSE2 (2 doubles per step) with a scalar tail.
# Only unaligned loads/stores are used, and no alignment is assumed.

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r14

	testq	%rdi, %rdi
	jle	.Lret

	leaq	(,%rdi,8), %rbx		# row stride in bytes = n*8
	movq	%rdi, %r12
	andq	$-2, %r12		# vector limit = n & ~1
	movq	%rdi, %r14		# rows remaining

.Lrow:
	movsd	(%r8), %xmm1		# yi = y_2[i]
	unpcklpd	%xmm1, %xmm1	# xmm1 = [yi, yi]
	xorpd	%xmm0, %xmm0		# vector accumulator for x1[i]
	xorl	%eax, %eax		# j = 0

.Lvec:
	cmpq	%r12, %rax
	jge	.Lvec_done
	movupd	(%r9,%rax,8), %xmm2	# a = A[i][j..j+1]
	movupd	(%rcx,%rax,8), %xmm3	# y_1[j..j+1]
	mulpd	%xmm2, %xmm3
	addpd	%xmm3, %xmm0		# acc += a * y_1
	mulpd	%xmm1, %xmm2		# a * yi
	movupd	(%rdx,%rax,8), %xmm4	# x2[j..j+1]
	addpd	%xmm2, %xmm4
	movupd	%xmm4, (%rdx,%rax,8)
	addq	$2, %rax
	jmp	.Lvec

.Lvec_done:
	# horizontal sum of xmm0 into low lane
	movapd	%xmm0, %xmm3
	unpckhpd	%xmm3, %xmm3
	addsd	%xmm3, %xmm0

.Ltail:
	cmpq	%rdi, %rax
	jge	.Ltail_done
	movsd	(%r9,%rax,8), %xmm2
	movsd	(%rcx,%rax,8), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm0
	mulsd	%xmm1, %xmm2
	movsd	(%rdx,%rax,8), %xmm4
	addsd	%xmm2, %xmm4
	movsd	%xmm4, (%rdx,%rax,8)
	incq	%rax
	jmp	.Ltail

.Ltail_done:
	addsd	(%rsi), %xmm0		# x1[i] += row dot product
	movsd	%xmm0, (%rsi)

	addq	%rbx, %r9		# next row of A
	addq	$8, %rsi		# next x1 element
	addq	$8, %r8			# next y_2 element
	decq	%r14
	jnz	.Lrow

.Lret:
	popq	%r14
	popq	%r12
	popq	%rbx
	ret

	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
