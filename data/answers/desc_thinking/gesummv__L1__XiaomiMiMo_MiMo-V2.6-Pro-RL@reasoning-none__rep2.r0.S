	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx

	# Arguments:
	# n: %rdi
	# alpha: %xmm0
	# beta: %xmm1
	# A: %rcx (moved from %rdx)
	# B: %r8
	# tmp: %r9
	# x: 8(%rbp) (original stack before pushes, let's fetch)
	# y: 16(%rbp)

	# Wait, standard SysV args:
	# n: %rdi
	# alpha: %xmm0
	# beta: %xmm1
	# A: %rsi
	# B: %rdx
	# tmp: %rcx
	# x: %r8
	# y: %r9
	# Ah, the prototype is: (long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8 = x
	# r9 = y

	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r12		# r12 = A
	movq	%rdx, %r13		# r13 = B
	movq	%rcx, %r14		# r14 = tmp
	movq	%r8, %rbx		# rbx = x
	movq	%r9, %rax		# rax = y

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm10	# ymm10 = alpha (4x)
	vbroadcastsd %xmm1, %ymm11	# ymm11 = beta (4x)

	xorl	%r8d, %r8d		# r8 = i

.L_outer:
	cmpq	%r15, %r8
	jge	.L_done

	# Prepare row pointers
	movq	%r8, %rdi
	imulq	%r15, %rdi
	leaq	(%r12,%rdi,8), %rsi	# rsi = &A[i][0]
	leaq	(%r13,%rdi,8), %rdi	# rdi = &B[i][0]

	vpxor	%ymm4, %ymm4, %ymm4	# accA
	vpxor	%ymm5, %ymm5, %ymm5	# accB
	vpxor	%ymm6, %ymm6, %ymm6	# accA_lo
	vpxor	%ymm7, %ymm7, %ymm7	# accB_lo

	movq	%r15, %rcx
	xorl	%edx, %edx

.L_inner:
	cmpq	$4, %rcx
	jb	.L_tail

	# Load x[j]
	vmovupd	(%rbx,%rdx,8), %ymm0	# ymm0 = x[j..j+3]

	# Load A row
	vmovupd	(%rsi,%rdx,8), %ymm2
	vfmadd231pd %ymm0, %ymm2, %ymm4

	# Load B row
	vmovupd	(%rdi,%rdx,8), %ymm3
	vfmadd231pd %ymm0, %ymm3, %ymm5

	addq	$4, %rdx
	subq	$4, %rcx
	jmp	.L_inner

.L_tail:
	testq	%rcx, %rcx
	jz	.L_reductions

	# Handle remaining < 4 elements using scalar/sse
.L_scalar_loop:
	# Load x
	vmovsd	(%rbx,%rdx,8), %xmm0

	# Load A
	vmovsd	(%rsi,%rdx,8), %xmm2
	vfmadd231sd %xmm0, %xmm2, %xmm6

	# Load B
	vmovsd	(%rdi,%rdx,8), %xmm3
	vfmadd231sd %xmm0, %xmm3, %xmm7

	incq	%rdx
	decq	%rcx
	jnz	.L_scalar_loop

.L_reductions:
	# Combine scalar accs into vector accs
	vxpd	%ymm6, %ymm6, %ymm6	# Just to zero uppers? No.
	# We need to sum the horizontal lanes of ymm4 and ymm5.
	# But we also added tail contributions in ymm6 and ymm7 (only lower lane).
	# Actually ymm6/ymm7 were used as accumulators for scalar work, mainly lower lane.

	# A_acc = sum(ymm4) + sum(ymm6) roughly? No.
	# Let's just extract the scalar parts.
	# ymm4 holds sum of 4-vector chunks.
	# ymm6 holds sum of tail chunks (only lane 0).

	vextractf128 $1, %ymm4, %xmm2	# high 128 of ymm4
	vaddpd	%xmm2, %xmm4, %xmm4	# xmm4 = 2x2sum
	vhaddpd	%xmm4, %xmm4, %xmm4	# xmm4 = total sum
	vaddsd	%xmm6, %xmm4, %xmm4	# add tail

	vextractf128 $1, %ymm5, %xmm3	# high 128 of ymm5
	vaddpd	%xmm3, %xmm5, %xmm5	# xmm5 = 2x2sum
	vhaddpd	%xmm5, %xmm5, %xmm5	# xmm5 = total sum
	vaddsd	%xmm7, %xmm5, %xmm5	# add tail

	# Store tmp[i]
	vmovsd	%xmm4, (%r14,%r8,8)

	# y[i] = alpha * tmp[i] + beta * y_acc
	vmulsd	%xmm10, %xmm4, %xmm4	# alpha * tmp[i]
	vfmadd231sd %xmm11, %xmm5, %xmm4	# + beta * Bx
	vmovsd	%xmm4, (%rax,%r8,8)

	incq	%r8
	jmp	.L_outer

.L_done:
	vzeroupper
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
