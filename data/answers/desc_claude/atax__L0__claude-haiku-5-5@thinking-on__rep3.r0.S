	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use:
#   r12 = m, r13 = n, r14 = A (base), r15 = x, rbx = y, rbp = tmp
#   r10 = i, r11 = pointer to row i of A, rcx = j, rax = scratch
#   xmm0 = running dot product, xmm3 = tmp[i] broadcast to both lanes
#
# The dot product is accumulated in the same left-to-right order as the
# reference loop, so results are bit-identical to the C version. The y
# update is vectorized across j (2 doubles per step); each y[j] still gets
# the same sequence of operations, so this is also exact.

atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8,  %rbx		# y
	movq	%r9,  %rbp		# tmp

	# y[j] = 0.0 for j in [0, n)
	pxor	%xmm0, %xmm0
	xorl	%eax, %eax
.Lzero_y:
	cmpq	%r13, %rax
	jge	.Lzero_y_done
	movsd	%xmm0, (%rbx,%rax,8)
	incq	%rax
	jmp	.Lzero_y
.Lzero_y_done:

	xorq	%r10, %r10		# i = 0
.Lrow_loop:
	cmpq	%r12, %r10
	jge	.Ldone

	# r11 = &A[i*n]
	movq	%r10, %rax
	imulq	%r13, %rax
	leaq	(%r14,%rax,8), %r11

	# tmp[i] = sum_j A[i*n+j] * x[j]  (sequential order)
	pxor	%xmm0, %xmm0
	xorl	%ecx, %ecx
.Ldot_loop:
	cmpq	%r13, %rcx
	jge	.Ldot_done
	movsd	(%r11,%rcx,8), %xmm1
	mulsd	(%r15,%rcx,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Ldot_loop
.Ldot_done:
	movsd	%xmm0, (%rbp,%r10,8)	# tmp[i] = sum

	# xmm3 = {tmp[i], tmp[i]}
	movapd	%xmm0, %xmm3
	unpcklpd	%xmm3, %xmm3

	# y[j] += A[i*n+j] * tmp[i], vectorized two at a time
	movq	%r13, %rdx
	andq	$-2, %rdx		# largest even count <= n
	xorl	%ecx, %ecx
.Lupd_vec:
	cmpq	%rdx, %rcx
	jge	.Lupd_tail
	movupd	(%r11,%rcx,8), %xmm1
	mulpd	%xmm3, %xmm1
	movupd	(%rbx,%rcx,8), %xmm2
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rbx,%rcx,8)
	addq	$2, %rcx
	jmp	.Lupd_vec
.Lupd_tail:
	cmpq	%r13, %rcx
	jge	.Lrow_next
	movsd	(%r11,%rcx,8), %xmm1
	mulsd	%xmm3, %xmm1
	movsd	(%rbx,%rcx,8), %xmm2
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rbx,%rcx,8)

.Lrow_next:
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
