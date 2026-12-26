	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use:
#   rbx  = current source array     rbp  = current destination array
#   r12  = n-2 (last interior index) r13  = row stride in bytes (8n)
#   r14  = plane stride in bytes (8n^2)
#   r10  = -row stride              rax  = -plane stride
#   r15  = remaining phases (2*tsteps)
#   rdi  = i,  rsi = j,  rdx = k (loop counters)
#   r8   = source pointer to (i,j,k)
#   r9   = destination pointer to (i,j,k)
#   xmm7 = 0.125
#
# Each timestep performs two sweeps (A->B, then B->A). Instead of duplicating
# the sweep code, a phase loop runs 2*tsteps sweeps and swaps rbx/rbp after
# each one. An even number of sweeps leaves the final result in A.

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15
	shlq	$1, %r15                # r15 = 2*tsteps phases
	movq	%rdx, %rbx              # src = A
	movq	%rcx, %rbp              # dst = B

	leaq	-2(%rsi), %r12          # r12 = n-2
	movq	%rsi, %r13
	shlq	$3, %r13                # r13 = n*8 (row stride)
	movq	%rsi, %r14
	imulq	%rsi, %r14              # r14 = n*n
	shlq	$3, %r14                # r14 = n*n*8 (plane stride)

	movq	%r13, %r10
	negq	%r10                    # r10 = -row stride
	movq	%r14, %rax
	negq	%rax                    # rax = -plane stride

	movsd	.LC0(%rip), %xmm7       # xmm7 = 0.125

.Lphase:
	testq	%r15, %r15
	jz	.Ldone

	movq	$1, %rdi                # i = 1
.Li:
	movq	$1, %rsi                # j = 1
.Lj:
	# r8 = src + i*plane + j*row + 8  (point (i,j,1))
	# r9 = dst + i*plane + j*row + 8
	movq	%rdi, %r8
	imulq	%r14, %r8
	movq	%rsi, %r11
	imulq	%r13, %r11
	addq	%r11, %r8
	movq	%r8, %r9
	addq	%rbx, %r8
	addq	%rbp, %r9
	addq	$8, %r8
	addq	$8, %r9

	movq	%r12, %rdx              # k = n-2 points to process
.Lk:
	# c = A[i][j][k]
	movsd	(%r8), %xmm0
	movapd	%xmm0, %xmm1
	addsd	%xmm0, %xmm1            # xmm1 = 2c

	# i-direction term: 0.125*((A[i+1]-2c)+A[i-1])
	movsd	(%r8,%r14), %xmm2
	subsd	%xmm1, %xmm2
	addsd	(%r8,%rax), %xmm2
	mulsd	%xmm7, %xmm2
	addsd	%xmm2, %xmm0

	# j-direction term
	movsd	(%r8,%r13), %xmm2
	subsd	%xmm1, %xmm2
	addsd	(%r8,%r10), %xmm2
	mulsd	%xmm7, %xmm2
	addsd	%xmm2, %xmm0

	# k-direction term
	movsd	8(%r8), %xmm2
	subsd	%xmm1, %xmm2
	addsd	-8(%r8), %xmm2
	mulsd	%xmm7, %xmm2
	addsd	%xmm2, %xmm0

	movsd	%xmm0, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	decq	%rdx
	jnz	.Lk

	incq	%rsi
	cmpq	%r12, %rsi
	jle	.Lj

	incq	%rdi
	cmpq	%r12, %rdi
	jle	.Li

	# This sweep is done: swap source and destination
	xchgq	%rbx, %rbp
	decq	%r15
	jmp	.Lphase

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
	.align	8
.LC0:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
