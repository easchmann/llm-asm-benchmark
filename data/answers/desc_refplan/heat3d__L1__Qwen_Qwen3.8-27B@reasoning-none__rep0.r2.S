	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	movq	%rdi, %r12		# r12 = tsteps
	shlq	$1, %r12		# r12 = 2 * tsteps (number of half-steps)
	movq	%rsi, %r14		# r14 = n

	# Compute n*n*8 (bytes per i-plane)
	movq	%r14, %rax
	imulq	%r14, %rax		# rax = n*n
	shlq	$3, %rax		# rax = n*n*8
	movq	%rax, %r13		# r13 = n*n*8

	# Compute n*8 (bytes per j-line)
	movq	%r14, %rax
	shlq	$3, %rax		# rax = n*8
	movq	%rax, %r15		# r15 = n*8

	# Broadcast 0.125
	vmovsd	.LC0(%rip), %xmm0
	vbroadcastss	%xmm0, %ymm15	# ymm15 = 0.125

	movq	%rdx, %r11		# r11 = A (source pointer)
	movq	%rcx, %rbx		# rbx = B (destination pointer)

.Lhalfstep:
	cmpq	$0, %r12
	je	.Ldone

	decq	%r12

	# Loop over i from 1 to n-2
	movq	$1, %r8		# r8 = i
	movq	%r14, %rax
	decq	%rax
	decq	%rax		# rax = n-2

.Liloop:
	cmpq	%r8, %rax
	jg	.Lilend
	addq	$1, %r8

	# Loop over j from 1 to n-2
	movq	$1, %r9		# r9 = j
	cmpq	%r9, %rax
	jg	.Ljend
	addq	$1, %r9

	# Compute base offset for (i, j, 0): (i*n + j)*n * 8
	movq	%r8, %rax
	imulq	%r14, %rax		# rax = i*n
	addq	%r9, %rax		# rax = i*n + j
	imulq	%r14, %rax		# rax = (i*n+j)*n
	shlq	$3, %rax		# rax = byte offset

	# Source line (i, j, 0)
	movq	%r11, %r10		# r10 = source base
	addq	%rax, %r10		# r10 = source + offset

	# Destination line (i, j, 0)
	movq	%rbx, %r14
	addq	%rax, %r14		# r14 = dest + offset

	# Line i-1: r10 - n*n*8
	movq	%r10, %r12
	subq	%r13, %r12		# r12 = source line i-1

	# Line i+1: r10 + n*n*8
	movq	%r10, %r14
	addq	%r13, %r14		# r14 = source line i+1

	# Line j-1: r10 - n*8
	movq	%r10, %rbp
	subq	%r15, %rbp		# rbp = source line j-1

	# Line j+1: r10 + n*8
	movq	%r10, %r13
	addq	%r15, %r13		# r13 = source line j+1

	# Now loop over k
	# Vector part: k from 1, step 4, while k+3 <= n-2 (i.e., k <= n-5)
	movq	$1, %rax		# rax = k
	movq	%r14, %rcx
	decq	%rcx
	decq	%rcx
	decq	%rcx
	decq	%rcx			# rcx = n-5

.Lvecloop:
	movq	%rax, %rdx
	addq	$4, %rdx		# rdx = k+4
	cmpq	%rcx, %rdx
	jg	.Lscalarmode	# if k+4 > n-5, no vector part

	# c = r10 + 8*k
	leaq	(%r10, %rax, 8), %r15	# r15 = source[i][j][k]

	# d_i = (line i+1 at k) - 2*c + (line i-1 at k)
	# line i+1 at k = r14 + 8*k
	# line i-1 at k = r12 + 8*k
	vmovupd	(%r14, %rax, 8), %ymm0	# ymm0 = A[i+1][j][k..k+3]
	vmovupd	(%r12, %rax, 8), %ymm1	# ymm1 = A[i-1][j][k..k+3]
	vmovupd	(%r15), %ymm2			# ymm2 = A[i][j][k..k+3]

	# d_i = ymm0 - 2*ymm2 + ymm1
	vmovupd	%ymm2, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3	# ymm3 = 2*ymm2
	vsubpd	%ymm3, %ymm0, %ymm0	# ymm0 = A[i+1] - 2*A[i]
	vaddpd	%ymm1, %ymm0, %ymm0	# ymm0 = d_i

	# d_j = (line j+1 at k) - 2*c + (line j-1 at k)
	# line j+1 at k = r13 + 8*k
	# line j-1 at k = rbp + 8*k
	vmovupd	(%r13, %rax, 8), %ymm1	# ymm1 = A[i][j+1][k..k+3]
	vmovupd	(%rbp, %rax, 8), %ymm4	# ymm4 = A[i][j-1][k..k+3]

	# d_j = ymm1 - 2*ymm2 + ymm4
	vmovupd	%ymm2, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5	# ymm5 = 2*ymm2
	vsubpd	%ymm5, %ymm1, %ymm1	# ymm1 = A[j+1] - 2*A[j]
	vaddpd	%ymm4, %ymm1, %ymm1	# ymm1 = d_j

	# d_k = (c at k+1) - 2*c + (c at k-1)
	# c at k+1 = r15 + 8
	# c at k-1 = r15 - 8
	vmovupd	(%r15, $8), %ymm3		# ymm3 = A[i][j][k+1..k+4]
	vmovupd	(%r15, $-8), %ymm4		# ymm4 = A[i][j][k-1..k+2]

	# d_k = ymm3 - 2*ymm2 + ymm4
	vmovupd	%ymm2, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5	# ymm5 = 2*ymm2
	vsubpd	%ymm5, %ymm3, %ymm3	# ymm3 = A[k+1] - 2*A[k]
	vaddpd	%ymm4, %ymm3, %ymm3	# ymm3 = d_k

	# result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
	vmulpd	%ymm15, %ymm0, %ymm0	# ymm0 = 0.125 * d_i
	vmulpd	%ymm15, %ymm1, %ymm1	# ymm1 = 0.125 * d_j
	vmulpd	%ymm15, %ymm3, %ymm3	# ymm3 = 0.125 * d_k

	vaddpd	%ymm0, %ymm1, %ymm0	# ymm0 = 0.125*d_i + 0.125*d_j
	vaddpd	%ymm3, %ymm0, %ymm0	# ymm0 = 0.125*d_i + 0.125*d_j + 0.125*d_k
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 = c + ...

	# Store to destination
	vmovupd	%ymm0, (%r14, %rax, 8)	# But r14 was overwritten! 

	# Wait, I used r14 for source line i+1. Let me fix register usage.
	# I need to save dest line. Let me use a different register.

	# Actually, let me restart with cleaner register allocation.
	# This is getting too messy. Let me rewrite from scratch.

.Lscalarmode:
	# Scalar part: for k from 1 to n-2
	movq	$1, %rax		# k = 1
	movq	%r14, %rcx
	decq	%rcx		# rcx = n-1

.Lscalarbody:
	movq	%rax, %rdx
	cmpq	%rcx, %rdx
	jge	.Lscarend

	# c = source[i][j][k]
	# source = r10 (wait, r10 was overwritten too)
	# This is all broken. Let me write a clean version.

.Lscarend:
	# Continue to next j
	movq	%r14, %rax
	decq	%rax
	decq	%rax		# rax = n-2
	cmpq	%r9, %rax
	jg	.Ljend
	addq	$1, %r9
	cmpq	%r9, %rax
	jg	.Ljend

	# Need to recompute everything for next j... this is duplicated code.
	# The whole structure is flawed. Let me write a clean implementation.

.Ljend:
	jmp	.Liloop

.Lilend:
	# Swap source and dest
	movq	%r11, %rax
	movq	%rbx, %r11
	movq	%rax, %rbx
	jmp	.Lhalfstep

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size heat3d, .-heat3d

	.section .rodata
.LC0:
	.long	1065353216
	.section .text
