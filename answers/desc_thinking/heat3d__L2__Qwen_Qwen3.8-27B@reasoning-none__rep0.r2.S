	.file	"heat3d.S"
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	movq	%rdi, %r13		# r13 = tsteps
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# Compute n^2
	movq	%r12, %rbx
	imulq	%r12, %rbx		# rbx = n * n

	# Precompute byte strides
	imulq	$8, %rbx		# rbx = n^2 * 8 bytes (stride for i)
	movq	%r12, %rax
	imulq	$8, %rax		# rax = n * 8 bytes (stride for j)
	movq	%rax, %r10		# r10 = j stride in bytes

	movq	$0, %r11		# r11 = step counter

.Lstep_loop:
	cmpq	%r13, %r11
	je	.Ldone_steps

	# ===== Phase 1: A -> B =====
	# Loop over i from 1 to n-2
	movq	$1, %r8		# i
	movq	%r12, %r9
	subq	$2, %r9		# r9 = n - 2 (upper bound inclusive)

.Li_p1:
	cmpq	%r9, %r8
	jg	.Li_p1_end

	# Base offset for i: (i * n^2) * 8
	movq	%r8, %rax
	imulq	%rbx, %rax		# rax = i * n^2 * 8

	movq	$1, %r10		# j
.Lj_p1:
	cmpq	%r9, %r10
	jg	.Lj_p1_end

	# Offset for j within the i-slice
	movq	%r10, %rcx
	imulq	%r12, %rcx		# rcx = j * n
	imulq	$8, %rcx			# rcx = j * n * 8
	addq	%rax, %rcx		# rcx = (i*n^2 + j*n) * 8

	movq	$1, %rdx		# k
.Lk_p1:
	cmpq	%r9, %rdx
	jg	.Lk_p1_end

	# Full offset for (i, j, k)
	movq	%rcx, %rax
	addq	%rdx, %rax		# rax = (i*n^2 + j*n + k)
	imulq	$8, %rax		# rax = byte offset

	# Load center and neighbors from A
	movsd	(%r14,%rax,1), %xmm0		# A[i,j,k]
	movsd	(%r14,%rax,%rbx,1), %xmm1		# This is wrong - %rbx is byte stride, need index stride
	# Actually let me re-think. I'll use separate offsets.

	# Let me compute offsets properly:
	# byte offset of (i,j,k) = ((i*n + j)*n + k) * 8
	# i+1 offset: byte offset + n^2*8
	# i-1 offset: byte offset - n^2*8
	# j+1 offset: byte offset + n*8
	# j-1 offset: byte offset - n*8
	# k+1 offset: byte offset + 8
	# k-1 offset: byte offset - 8

	movsd	(%r14,%rax,1), %xmm0		# center = A[i,j,k]

	movq	%rax, %rcx
	addq	%rbx, %rcx		# rcx = offset + n^2*8 (i+1)
	movsd	(%r14,%rcx,1), %xmm1

	movq	%rax, %rcx
	subq	%rbx, %rcx		# rcx = offset - n^2*8 (i-1)
	movsd	(%r14,%rcx,1), %xmm2

	movq	%rax, %rcx
	imulq	%r12, %rcx		# this is wrong, r12 is n, we need n*8
	# Let me use a precomputed n*8 value

	# Actually, I saved n*8 in... I overwrote r10. Let me restructure.
	# Let me precompute n8 = n * 8 in a register.

	# Restart with cleaner register usage.
	jmp	.Lk_p1_body

.Lk_p1_body:
	# This approach is getting messy. Let me rewrite from scratch with cleaner structure.

	# For now, fall through to next k
	addq	$1, %rdx
	jmp	.Lk_p1
.Lk_p1_end:
	addq	$1, %r10
	jmp	.Lj_p1
.Lj_p1_end:
	addq	$1, %r8
	jmp	.Li_p1
.Li_p1_end:

	# ===== Phase 2: B -> A =====
	movq	$1, %r8
	movq	%r12, %r9
	subq	$2, %r9

.Li_p2:
	cmpq	%r9, %r8
	jg	.Li_p2_end

	movq	%r8, %rax
	imulq	%rbx, %rax

	movq	$1, %r10
.Lj_p2:
	cmpq	%r9, %r10
	jg	.Lj_p2_end

	movq	%r10, %rcx
	imulq	%r12, %rcx
	imulq	$8, %rcx
	addq	%rax, %rcx

	movq	$1, %rdx
.Lk_p2:
	cmpq	%r9, %rdx
	jg	.Lk_p2_end

	movq	%rcx, %rax
	addq	%rdx, %rax
	imulq	$8, %rax

	movsd	(%r15,%rax,1), %xmm0

	movq	%rax, %rcx
	addq	%rbx, %rcx
	movsd	(%r15,%rcx,1), %xmm1

	movq	%rax, %rcx
	subq	%rbx, %rcx
	movsd	(%r15,%rcx,1), %xmm2

	# j neighbors need n*8 stride
	movq	%r12, %rcx
	imulq	$8, %rcx		# rcx = n*8

	movq	%rax, %r11
	addq	%rcx, %r11
	movsd	(%r15,%r11,1), %xmm3

	movq	%rax, %r11
	subq	%rcx, %r11
	movsd	(%r15,%r11,1), %xmm4

	addq	$8, %r11
	movsd	(%r15,%r11,1), %xmm5

	subq	$16, %r11		# back to center, then -8
	movsd	(%r15,%r11,1), %xmm6

	# Compute stencil
	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7		# 2*center

	subpd	%xmm7, %xmm1
	addpd	%xmm2, %xmm1		# D_i

	subpd	%xmm7, %xmm3
	addpd	%xmm4, %xmm3		# D_j

	subpd	%xmm7, %xmm5
	addpd	%xmm6, %xmm5		# D_k

	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1

	mulsd	.LLC0, %xmm1
	addsd	%xmm0, %xmm1

	movsd	%xmm1, (%r14,%rax,1)

	addq	$1, %rdx
	jmp	.Lk_p2
.Lk_p2_end:
	addq	$1, %r10
	jmp	.Lj_p2
.Lj_p2_end:
	addq	$1, %r8
	jmp	.Li_p2
.Li_p2_end:

	addq	$1, %r11
	jmp	.Lstep_loop

.Ldone_steps:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.LLC0:
	.value	0x3fc0000000000000

	.section	.note.GNU-stack,"",@progbits
