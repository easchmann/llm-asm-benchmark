# heat3d: 3-D heat equation explicit stencil
# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Layout: element (i,j,k) is at index (i*n + j)*n + k
# Only interior points 1 <= i,j,k <= n-2 are updated.
# B = A + 0.125*(Di A + Dj A + Dk A), then swap A and B.
# Repeat for tsteps full steps (2*tsteps half-steps).

	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load 0.125 constant and broadcast to ymm15
	vbroadcastsd	.LC0(%rip), %ymm15

	# rdi = 2 * tsteps (number of half-steps)
	leaq	(,%rdi,2), %rdi

	# r15 = n
	movq	%rsi, %r15

	# r13 = 8*n (bytes per j-line within an i-plane)
	movq	%rsi, %r13
	shlq	$3, %r13

	# r12 = 8*n*n (bytes per i-plane)
	movq	%rsi, %rax
	imulq	%r13, %rax
	movq	%rax, %r12

	# r11 = vec_count = (n-2) / 4 (number of vector iterations over k)
	# Vector part handles k = 1, 5, 9, ... (groups of 4)
	# Scalar part handles the remainder
	subq	$2, %rsi              # rsi = n-2 (temporarily)
	movq	%rsi, %rax
	shrq	$2, %rax              # rax = (n-2)/4
	movq	%rax, %r11            # r11 = vec_count
	addq	$2, %rsi              # restore rsi = n

.Lhalf_loop:
	testq	%rdi, %rdi
	je	.Ldone_all

	# rdx = source, rcx = destination
	# Loop over i from 1 to n-2
	movq	$1, %r8

.Li_loop:
	# i < n-1?
	movq	%r15, %rax
	decq	%rax
	cmpq	%rax, %r8
	jge	.Lj_done

	# Loop over j from 1 to n-2
	movq	$1, %r9

.Lj_loop:
	movq	%r15, %rax
	decq	%rax
	cmpq	%rax, %r9
	jge	.Li_next

	# Compute byte offset for line (i, j): offset = i*r12 + j*r13
	movq	%r8, %rax
	imulq	%r12, %rax
	movq	%r9, %rcx
	imulq	%r13, %rcx
	addq	%rcx, %rax

	# Source line base for (i, j)
	movq	%rdx, %rbp
	addq	%rax, %rbp

	# Destination line base for (i, j)
	movq	%rcx, %rbx
	addq	%rax, %rbx

	# Vector part: k from 1, step 4, count = r11
	cmpq	$0, %r11
	jle	.Lskip_vector

	movq	$1, %r10

.Lvec_loop:
	cmpq	%r11, %r10
	jge	.Lvec_done

	# rcx = &A[i,j,k] = rbp + 8*r10
	leaq	(,%r10,8), %rcx
	addq	%rbp, %rcx

	# Load vectors
	# ymm0 = A[i,j,k..k+3] (center)
	vmovupd	(%rcx), %ymm0
	# ymm1 = A[i+1,j,k..k+3]
	vmovupd	%r12(%rcx), %ymm1
	# ymm2 = A[i-1,j,k..k+3]
	vmovupd	-%r12(%rcx), %ymm2
	# ymm3 = A[i,j+1,k..k+3]
	vmovupd	%r13(%rcx), %ymm3
	# ymm4 = A[i,j-1,k..k+3]
	vmovupd	-%r13(%rcx), %ymm4
	# ymm5 = A[i,j,k+1..k+4]
	vmovupd	8(%rcx), %ymm5
	# ymm6 = A[i,j,k-1..k+2]
	vmovupd	-8(%rcx), %ymm6

	# d_i = ymm1 - 2*ymm0 + ymm2
	vaddpd	%ymm0, %ymm0, %ymm7
	vsubpd	%ymm7, %ymm1, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm7

	# d_j = ymm3 - 2*ymm0 + ymm4
	vaddpd	%ymm0, %ymm0, %ymm1
	vsubpd	%ymm1, %ymm3, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1

	# d_k = ymm5 - 2*ymm0 + ymm6
	vaddpd	%ymm0, %ymm0, %ymm3
	vsubpd	%ymm3, %ymm5, %ymm3
	vaddpd	%ymm6, %ymm3, %ymm3

	# sum = d_i + d_j + d_k
	vaddpd	%ymm1, %ymm7, %ymm7
	vaddpd	%ymm3, %ymm7, %ymm7

	# result = center + 0.125 * sum
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	%ymm0, %ymm7, %ymm7

	# Store to rbx + 8*r10
	leaq	(,%r10,8), %rax
	addq	%rbx, %rax
	vmovupd	%ymm7, (%rax)

	addq	$4, %r10
	jmp	.Lvec_loop

.Lvec_done:
.Lskip_vector:
	# Scalar part: k from 1 + 4*vec_count to n-2
	leaq	(,%r11,4), %r10
	addq	$1, %r10

.Lscalar_loop:
	movq	%r15, %rax
	decq	%rax
	cmpq	%rax, %r10
	jge	.Lscalar_done

	# rcx = &A[i,j,k] = rbp + 8*r10
	leaq	(,%r10,8), %rcx
	addq	%rbp, %rcx

	# Load center
	vmovupd	(%rcx), %xmm0

	# d_i
	vmovupd	%r12(%rcx), %xmm1
	vmovupd	-%r12(%rcx), %xmm2
	vaddpd	%xmm0, %xmm0, %xmm3
	vsubpd	%xmm3, %xmm1, %xmm3
	vaddpd	%xmm2, %xmm3, %xmm3

	# d_j
	vmovupd	%r13(%rcx), %xmm1
	vmovupd	-%r13(%rcx), %xmm2
	vaddpd	%xmm0, %xmm0, %xmm4
	vsubpd	%xmm4, %xmm1, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm4

	# d_k
	vmovupd	8(%rcx), %xmm1
	vmovupd	-8(%rcx), %xmm2
	vaddpd	%xmm0, %xmm0, %xmm5
	vsubpd	%xmm5, %xmm1, %xmm5
	vaddpd	%xmm2, %xmm5, %xmm5

	# sum
	vaddpd	%xmm4, %xmm3, %xmm3
	vaddpd	%xmm5, %xmm3, %xmm3

	# result
	vmulpd	%ymm15, %xmm3, %xmm3
	vaddpd	%xmm0, %xmm3, %xmm3

	# store
	leaq	(,%r10,8), %rax
	addq	%rbx, %rax
	vmovupd	%xmm3, (%rax)

	incq	%r10
	jmp	.Lscalar_loop

.Lscalar_done:
	# Next j
	addq	$1, %r9
	jmp	.Lj_loop

.Li_next:
	# Next i
	addq	$1, %r8
	jmp	.Li_loop

.Lj_done:
	# Swap source and destination
	xchgq	%rdx, %rcx
	decq	%rdi
	jmp	.Lhalf_loop

.Ldone_all:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section	.rodata
	.align 8
.LC0:
	.long	0x3F800000, 0x00000000
	.size	.LC0, 8

	.section	.note.GNU-stack,"",@progbits
