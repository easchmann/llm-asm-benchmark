.file	"heat3d.S"
.text
.globl heat3d
.type	heat3d, @function

# 0.125 as a double, repeated 4 times for 256-bit ymm
.align 16
.L_0125:
	.long	1060261356
	.long	1060261356
	.long	1060261356
	.long	1060261356

	.align 16
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Parameters: rdi=tsteps, rsi=n, rdx=A, rcx=B
	movq	%rdi, %r15		# r15 = tsteps (will use for half-step counting)
	movq	%rsi, %r14		# r14 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Compute 8*n and 8*n*n
	movq	%r14, %rax
	shlq	$3, %rax			# rax = 8*n
	movq	%rax, %r10		# r10 = 8*n
	movq	%rax, %r11
	imulq	%r14, %r11		# r11 = 8*n*n

	# Load 0.125 into ymm15
	vmovupd	.L_0125(%rip), %ymm15

	# half_steps = 2 * tsteps
	movq	%r15, %rax
	shlq	$1, %rax
	cmpq	$0, %rax
	je	.Ldone

	# source = A, dest = B
	movq	%r12, %rdx		# rdx = source base
	movq	%rcx, %rcx		# rcx = dest base

.Lhalf_loop:
	# i loop: i = 1 to n-2 (inclusive), i.e., i < n-1
	movq	$1, %r8
	movq	%r14, %rax
	decq	%rax			# rax = n-1
.Li_loop:
	cmpq	%rax, %r8
	jge	.Li_loop_end

	# j loop: j = 1 to n-2 (inclusive), i.e., j < n-1
	movq	$1, %r9
	movq	%r14, %rax
	decq	%rax			# rax = n-1
.Lj_loop:
	cmpq	%rax, %r9
	jge	.Lj_loop_end

	# offset = i * 8*n*n + j * 8*n
	movq	%r8, %rax
	imulq	%r11, %rax		# rax = i * 8*n*n
	movq	%r9, %r10
	imulq	%r10, %r10		# r10 = j * 8*n
	addq	%r10, %rax		# rax = offset

	# rax = base offset for (i,j,0)
	# source line base
	movq	%rdx, %r12
	addq	%rax, %r12		# r12 = source line (i,j,0)
	# dest line base
	movq	%rcx, %r14
	addq	%rax, %r14		# r14 = dest line (i,j,0)

	# Compute neighbor line base pointers
	# i-1 line: r12 - r11
	movq	%r12, %rbx
	subq	%r11, %rbx		# rbx = source line i-1, j
	# i+1 line: r12 + r11
	movq	%r12, %r13
	addq	%r11, %r13		# r13 = source line i+1, j
	# j-1 line: r12 - 8*n
	movq	%r12, %r15
	subq	%r10, %r15		# r15 = source line i, j-1  (r10 = 8*n)
	# j+1 line: r12 + 8*n
	movq	%r12, %rbp
	addq	%r10, %rbp		# rbp = source line i, j+1

	# k loop
	movq	$1, %r8			# k = 1
	movq	%r14, %rax
	decq	%rax			# rax = n-1 (exclusive upper bound for k)

	# Vector part end: 1 + ((n-2) & -4)
	movq	%r14, %rax
	subq	$2, %rax		# rax = n-2
	andq	$-4, %rax		# rax = (n-2) & ~3
	addq	$1, %rax		# rax = 1 + ((n-2) & -4)
	movq	%rax, %r9		# r9 = vector end for k

.Lk_vec_loop:
	cmpq	%r9, %r8
	jge	.Lk_scalar_loop

	# k offset in bytes
	movq	%r8, %rax
	shlq	$3, %rax			# rax = 8*k

	# Load center c = A[i,j,k]
	movq	%r12, %r10
	addq	%rax, %r10		# r10 = &A[i,j,k]
	vmovupd	(%r10), %ymm1		# ymm1 = c (4 elements)

	# Load i+1: rbx is i-1, r13 is i+1
	# Actually rbx = i-1 line, r13 = i+1 line
	# Wait: rbx = source line i-1, j; r13 = source line i+1, j
	movq	%r13, %r10
	addq	%rax, %r10		# r10 = &A[i+1,j,k..k+3]
	vmovupd	(%r10), %ymm2		# ymm2 = A[i+1,j,k..]

	movq	%rbx, %r10
	addq	%rax, %r10		# r10 = &A[i-1,j,k..k+3]
	vmovupd	(%r10), %ymm3		# ymm3 = A[i-1,j,k..]

	# Load j+1: rbp = source line i, j+1
	movq	%rbp, %r10
	addq	%rax, %r10		# r10 = &A[i,j+1,k..]
	vmovupd	(%r10), %ymm4		# ymm4 = A[i,j+1,k..]

	# Load j-1: r15 = source line i, j-1
	movq	%r15, %r10
	addq	%rax, %r10		# r10 = &A[i,j-1,k..]
	vmovupd	(%r10), %ymm5		# ymm5 = A[i,j-1,k..]

	# Compute d_i = A[i+1] - 2*c + A[i-1]
	vaddpd	%ymm1, %ymm1, %ymm0		# ymm0 = 2*c
	vsubpd	%ymm0, %ymm2, %ymm0		# ymm0 = A[i+1] - 2*c
	vaddpd	%ymm3, %ymm0, %ymm0		# ymm0 = d_i

	# Compute d_j = A[j+1] - 2*c + A[j-1]
	vsubpd	%ymm0, %ymm5, %ymm0		# Hmm, I need to be careful
	# Let me redo: I need 2*c again. ymm1 still has c.
	vaddpd	%ymm1, %ymm1, %ymm3		# ymm3 = 2*c (reuse ymm3 since we already loaded A[i-1])
	vsubpd	%ymm3, %ymm4, %ymm3		# ymm3 = A[j+1] - 2*c
	vaddpd	%ymm5, %ymm3, %ymm3		# ymm3 = d_j

	# Compute d_k = A[i,j,k+1] - 2*c + A[i,j,k-1]
	# A[i,j,k+1] is at r12 + 8*k + 8
	# A[i,j,k-1] is at r12 + 8*k - 8
	# But we're doing 4 elements at a time starting at k, so:
	# For the 4 elements at positions k, k+1, k+2, k+3:
	#   A[.,k+1] for the group starting at k means element k+1, k+2, k+3, k+4
	#   A[.,k-1] for the group starting at k means element k-1, k, k+1, k+2
	# So we load from r12 + 8*k + 8 and r12 + 8*k - 8
	movq	%r12, %r10
	addq	%rax, %r10
	addq	$8, %r10			# r10 = &A[i,j,k+1..k+4]
	vmovupd	(%r10), %ymm4		# ymm4 = A[i,j,k+1..k+4]

	movq	%r12, %r10
	addq	%rax, %r10
	subq	$8, %r10			# r10 = &A[i,j,k-1..k+2]
	vmovupd	(%r10), %ymm5		# ymm5 = A[i,j,k-1..k+2]

	# d_k = A[i,j,k+1..] - 2*c + A[i,j,k-1..]
	vaddpd	%ymm1, %ymm1, %ymm2		# ymm2 = 2*c (ymm1 still has c)
	vsubpd	%ymm2, %ymm4, %ymm2		# ymm2 = A[i,j,k+1] - 2*c
	vaddpd	%ymm5, %ymm2, %ymm2		# ymm2 = d_k

	# result = 0.125*d_i + 0.125*d_j + 0.125*d_k + c
	vmulpd	%ymm15, %ymm0, %ymm0		# ymm0 = 0.125*d_i
	vmulpd	%ymm15, %ymm3, %ymm3		# ymm3 = 0.125*d_j
	vmulpd	%ymm15, %ymm2, %ymm2		# ymm2 = 0.125*d_k
	vaddpd	%ymm3, %ymm0, %ymm0		# ymm0 = 0.125*d_i + 0.125*d_j
	vaddpd	%ymm2, %ymm0, %ymm0		# ymm0 = 0.125*d_i + 0.125*d_j + 0.125*d_k
	vaddpd	%ymm1, %ymm0, %ymm0		# ymm0 = result = ... + c

	# Store to dest
	movq	%r14, %r10
	addq	%rax, %r10		# r10 = &B[i,j,k..k+3]
	vmovupd	%ymm0, (%r10)

	# Advance k by 4
	addq	$4, %r8
	jmp	.Lk_vec_loop

.Lk_scalar_loop:
	cmpq	%rax, %r8			# rax = n-1 (exclusive upper bound for k)
	jge	.Lj_loop_end

	# Scalar: process single element at k
	movq	%r8, %rax
	shlq	$3, %rax			# rax = 8*k

	# Load center
	movq	%r12, %r10
	addq	%rax, %r10
	vmovsd	(%r10), %xmm1		# xmm1 = c

	# Load i+1
	movq	%r13, %r10
	addq	%rax, %r10
	vmovsd	(%r10), %xmm2		# xmm2 = A[i+1,j,k]

	# Load i-1
	movq	%rbx, %r10
	addq	%rax, %r10
	vmovsd	(%r10), %xmm3		# xmm3 = A[i-1,j,k]

	# Load j+1
	movq	%rbp, %r10
	addq	%rax, %r10
	vmovsd	(%r10), %xmm4		# xmm4 = A[i,j+1,k]

	# Load j-1
	movq	%r15, %r10
	addq	%rax, %r10
	vmovsd	(%r10), %xmm5		# xmm5 = A[i,j-1,k]

	# d_i = A[i+1] - 2*c + A[i-1]
	vaddsd	%xmm1, %xmm1, %xmm0		# xmm0 = 2*c
	vsubsd	%xmm0, %xmm2, %xmm0		# xmm0 = A[i+1] - 2*c
	vaddsd	%xmm3, %xmm0, %xmm0		# xmm0 = d_i

	# d_j
	vaddsd	%xmm1, %xmm1, %xmm3		# xmm3 = 2*c
	vsubsd	%xmm3, %xmm4, %xmm3		# xmm3 = A[j+1] - 2*c
	vaddsd	%xmm5, %xmm3, %xmm3		# xmm3 = d_j

	# d_k
	movq	%r12, %r10
	addq	%rax, %r10
	addq	$8, %r10
	vmovsd	(%r10), %xmm4		# xmm4 = A[i,j,k+1]

	movq	%r12, %r10
	addq	%rax, %r10
	subq	$8, %r10
	vmovsd	(%r10), %xmm5		# xmm5 = A[i,j,k-1]

	vaddsd	%xmm1, %xmm1, %xmm2		# xmm2 = 2*c
	vsubsd	%xmm2, %xmm4, %xmm2		# xmm2 = A[k+1] - 2*c
	vaddsd	%xmm5, %xmm2, %xmm2		# xmm2 = d_k

	# result = 0.125*d_i + 0.125*d_j + 0.125*d_k + c
	vmovupd	.L_0125(%rip), %xmm0		# Hmm, I need 0.125 scalar
	# Let me load 0.125 into a separate scalar register
	# Actually, let me use vcvtsd2sd or just load the first 8 bytes
	# Let me use a different approach: load 0.125 as scalar
	vmovsd	.L_0125(%rip), %xmm3		# Wait, ymm15 has 0.125 broadcast, but for scalar...
	# Let me just load 0.125 scalar. The first 8 bytes of .L_0125 is 0.125.
	# But I already used .L_0125. Let me load it.
	# Actually, I can extract from ymm15, or just reload.
	# Let me use a simpler approach: I'll load 0.125 into xmm3.
	# But wait, I'm using xmm0, xmm2, xmm3, xmm4, xmm5 already.
	# Let me restructure the scalar part to use fewer registers.

	# Let me redo scalar more carefully:
	# I have xmm1=c, xmm0=d_i, xmm3=d_j, xmm2=d_k
	# I need 0.125. Let me load it into a temp.
	# Use xmm4 (which was overwritten) - no, let me use a different approach.
	# Load 0.125 into xmm4
	vmovsd	.L_0125(%rip), %xmm4		# xmm4 = 0.125
	vmulsd	%xmm4, %xmm0, %xmm0		# xmm0 = 0.125*d_i
	vmulsd	%xmm4, %xmm3, %xmm3		# xmm3 = 0.125*d_j
	vmulsd	%xmm4, %xmm2, %xmm2		# xmm2 = 0.125*d_k
	vaddsd	%xmm3, %xmm0, %xmm0		# xmm0 = 0.125*(d_i + d_j)
	vaddsd	%xmm2, %xmm0, %xmm0		# xmm0 = 0.125*(d_i + d_j + d_k)
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = result

	# Store
	movq	%r14, %r10
	addq	%rax, %r10
	vmovsd	%xmm0, (%r10)

	addq	$1, %r8
	jmp	.Lk_scalar_loop

.Lj_loop_end:
	addq	$1, %r9
	jmp	.Lj_loop

.Li_loop_end:
	addq	$1, %r8
	jmp	.Li_loop

	# Swap source and dest
	movq	%rdx, %rax
	movq	%rcx, %rdx
	movq	%rax, %rcx

	# Decrement half-step counter
	decq	%r15
	cmpq	$0, %r15
	jne	.Lhalf_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size	heat3d, .-heat3d
.ident	"GCC: (GNU) 12.0.0"
