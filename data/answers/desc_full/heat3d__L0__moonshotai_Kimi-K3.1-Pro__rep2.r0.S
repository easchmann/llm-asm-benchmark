	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rbx = source array, r12 = destination array.
	# There are two stencil passes per time step; swapping these pointers
	# after each pass implements A -> B, then B -> A, and so on.
	movq	%rdx, %rbx
	movq	%rcx, %r12
	leaq	(%rdi,%rdi), %rbp

	# r13 = n - 2, the number of interior points in each dimension.
	movq	%rsi, %r13
	subq	$2, %r13

	# r14 = row stride in bytes, r15 = plane stride in bytes.
	movq	%rsi, %r14
	shlq	$3, %r14
	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15

	# Negative strides used for the i-1 and j-1 neighbors.
	movq	%r15, %rdi
	negq	%rdi
	movq	%r14, %rax
	negq	%rax

	vbroadcastsd	.LC_eighth(%rip), %ymm14
	vbroadcastsd	.LC_two(%rip), %ymm15

.Lpass:
	# Start at (i,j,k) = (1,1,1).
	leaq	(%rbx,%r15), %r8
	addq	%r14, %r8
	addq	$8, %r8
	leaq	(%r12,%r15), %r9
	addq	%r14, %r9
	addq	$8, %r9

	movq	%r13, %rsi		# i loop count
.Li_loop:
	movq	%r13, %rdx		# j loop count

.Lj_loop:
	movq	%r8, %r10		# source cursor at k = 1
	movq	%r9, %r11		# destination cursor at k = 1
	movq	%r13, %rcx		# remaining interior k values

	cmpq	$4, %rcx
	jb	.Lk_scalar

	.p2align 4
.Lk_vector:
	# ymm0 = center, ymm1 = 2 * center.
	vmovupd	(%r10), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm1

	# i-direction second difference, multiplied by 0.125.
	vmovupd	(%r10,%r15), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r10,%rdi), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2

	# j-direction term, accumulated with the i-direction term.
	vmovupd	(%r10,%r14), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%r10,%rax), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm14, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	# k-direction term, followed by the final addition of the center.
	vmovupd	8(%r10), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	-8(%r10), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm14, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2

	vmovupd	%ymm2, (%r11)
	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lk_vector

	testq	%rcx, %rcx
	jz	.Lk_done

.Lk_scalar:
	vmovsd	(%r10), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm1

	vmovsd	(%r10,%r15), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r10,%rdi), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2

	vmovsd	(%r10,%r14), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%r10,%rax), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmovsd	8(%r10), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	-8(%r10), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm14, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2

	vmovsd	%xmm2, (%r11)
	addq	$8, %r10
	addq	$8, %r11
	decq	%rcx
	jnz	.Lk_scalar

.Lk_done:
	# Advance to the next j row.
	addq	%r14, %r8
	addq	%r14, %r9
	decq	%rdx
	jnz	.Lj_loop

	# After the last j row, adding two row strides advances the saved
	# cursors to (i+1, j=1, k=1).
	leaq	(%r8,%r14,2), %r8
	leaq	(%r9,%r14,2), %r9
	decq	%rsi
	jnz	.Li_loop

	xchgq	%rbx, %r12
	decq	%rbp
	jnz	.Lpass

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align	3
.LC_eighth:
	.double	0.125
.LC_two:
	.double	2.0

	.section	.note.GNU-stack,"",@progbits
