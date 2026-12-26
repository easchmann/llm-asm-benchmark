	.section .rodata
	.p2align 3
.Lheat3d_two:
	.double 2.0
.Lheat3d_eighth:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	# Defensive early returns; the stated contract already excludes these.
	testq	%rdi, %rdi
	jle	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r12 = remaining timesteps
	# r13 = m = n - 2
	# r14 = A base, r15 = B base
	# rdx = plane stride Si = 8*n*n
	# rcx = row stride Sj = 8*n
	movq	%rdi, %r12
	leaq	-2(%rsi), %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	movq	%rsi, %rax
	imulq	%rsi, %rax
	leaq	0(,%rax,8), %rdx
	leaq	0(,%rsi,8), %rcx

	vbroadcastsd	.Lheat3d_two(%rip), %ymm14
	vbroadcastsd	.Lheat3d_eighth(%rip), %ymm15

.Ltime_loop:
	# First sweep: source A, destination B.
	movq	%r14, %rbx
	movq	%r15, %rbp

.Lsweep_start:
	# Start both pointers at element (1,1,1).
	leaq	(%rdx,%rcx), %rax
	leaq	8(%rbx,%rax), %r8
	leaq	8(%rbp,%rax), %r9

	# rdi = remaining i planes.
	movq	%r13, %rdi
.Li_loop:
	# rsi = remaining j rows in this plane.
	movq	%r13, %rsi
.Lj_loop:
	# r11 = end of the four-element vector portion.
	# r10 = end of the complete interior k row.
	movq	%r13, %rax
	andq	$-4, %rax
	leaq	(%r8,%rax,8), %r11
	leaq	(%r8,%r13,8), %r10

	cmpq	%r11, %r8
	je	.Lscalar_check

.Lvector_loop:
	# ymm0 = center, ymm1 = 2.0 * center.
	vmovupd	(%r8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm1

	# i direction: 0.125 * ((A[i+1] - 2*center) + A[i-1]).
	vmovupd	(%r8,%rdx), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	movq	%r8, %rax
	subq	%rdx, %rax
	vmovupd	(%rax), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2

	# j direction, then accumulate i_term + j_term.
	vmovupd	(%r8,%rcx), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	movq	%r8, %rax
	subq	%rcx, %rax
	vmovupd	(%rax), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	# k direction, then accumulate the k term and finally the center.
	vmovupd	8(%r8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	-8(%r8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2

	vmovupd	%ymm2, (%r9)
	addq	$32, %r8
	addq	$32, %r9
	cmpq	%r11, %r8
	jne	.Lvector_loop

.Lscalar_check:
	cmpq	%r10, %r8
	je	.Lrow_done

.Lscalar_loop:
	# Scalar tail, using exactly the same operation order as the vectors.
	vmovsd	(%r8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm1

	vmovsd	(%r8,%rdx), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	movq	%r8, %rax
	subq	%rdx, %rax
	vmovsd	(%rax), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2

	vmovsd	(%r8,%rcx), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	movq	%r8, %rax
	subq	%rcx, %rax
	vmovsd	(%rax), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmovsd	8(%r8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	-8(%r8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2

	vmovsd	%xmm2, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	cmpq	%r10, %r8
	jne	.Lscalar_loop

.Lrow_done:
	# The pointers are at k=n-1. Skip two elements to reach
	# (i,j+1,1), or the corresponding position after the last row.
	addq	$16, %r8
	addq	$16, %r9
	decq	%rsi
	jne	.Lj_loop

	# Move from (i,n-1,1) to (i+1,1,1).
	leaq	(%rcx,%rcx), %rax
	addq	%rax, %r8
	addq	%rax, %r9
	decq	%rdi
	jne	.Li_loop

	# If the source was A, run the second complete sweep B -> A.
	# Otherwise both sweeps for this timestep have finished.
	cmpq	%r14, %rbx
	jne	.Ltimestep_done
	movq	%r15, %rbx
	movq	%r14, %rbp
	jmp	.Lsweep_start

.Ltimestep_done:
	decq	%r12
	jne	.Ltime_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
.Lreturn:
	ret

	.size heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
