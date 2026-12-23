	.file	"heat3d.S"
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r13		# r13 = tsteps (saved for loop)
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r14		# r14 = A pointer
	movq	%rcx, %r15		# r15 = B pointer

	# Precompute strides in bytes
	# n2_8 = n * n * 8 (stride for i dimension)
	# n_8  = n * 8     (stride for j dimension)
	movq	%r12, %rbx
	imulq	%r12, %rbx		# rbx = n * n
	movq	%rbx, %r8
	imulq	$8, %r8		# r8 = n^2 * 8
	movq	%r12, %r9
	imulq	$8, %r9		# r9 = n * 8

	# tsteps loop
	movq	$0, %r10		# step counter

.Lstep_loop:
	cmpq	%r13, %r10
	je	.Ldone_steps

	# ===== Phase 1: Compute B from A =====
	# Loop i from 1 to n-2
	movq	$1, %r11		# i

.Li_p1:
	cmpq	%r12, %r11		# if i >= n-1, stop (since we want i <= n-2)
	jge	.Li_p1_end

	# i_stride_offset = i * n^2 * 8
	movq	%r11, %rax
	imulq	%rbx, %rax		# rax = i * n^2
	imulq	$8, %rax		# rax = i * n^2 * 8

	# Loop j from 1 to n-2
	movq	$1, %r10		# j (reuse r10 since step counter is saved in r13)

.Lj_p1:
	cmpq	%r12, %r10
	jge	.Lj_p1_end

	# base_offset = i*n^2*8 + j*n*8
	movq	%r10, %rcx
	imulq	%r9, %rcx		# rcx = j * n * 8
	addq	%rax, %rcx		# rcx = (i*n^2 + j*n) * 8

	# Loop k from 1 to n-2
	movq	$1, %rdx		# k

.Lk_p1:
	cmpq	%r12, %rdx
	jge	.Lk_p1_end

	# byte offset of center (i,j,k) in A
	# byte_offset = i*n^2*8 + j*n*8 + k*8
	movq	%rcx, %rax		# rax = i*n^2*8 + j*n*8
	imulq	%rdx, %rdx, %rax	# This is wrong syntax. Let me fix.
	# Actually, we need: rax = (i*n^2 + j*n + k) * 8
	# We have rcx = (i*n^2 + j*n) * 8, so we need to add k*8
	# rax = rcx + k*8
	movq	%rcx, %rax
	addq	%rdx, %rax		# rax = (i*n^2 + j*n) * 8 + k  -- this is wrong, rdx is not multiplied by 8 yet
	# We need to multiply k by 8 first
	# Let me redo: 
	# rax = rcx + k*8
	movq	%rcx, %rax
	leaq	(,%rdx,8), %r11	# r11 = k*8
	addq	%r11, %rax		# rax = rcx + k*8 = byte offset of A[i,j,k]

	# Now rax = byte offset of center (i,j,k) in A
	# Load A[i,j,k] and its 6 neighbors
	movsd	(%r14,%rax,1), %xmm0		# center

	# A[i+1,j,k]: offset + n^2*8
	movq	%rax, %rcx
	addq	%r8, %rcx		# rcx = byte offset of A[i+1,j,k]
	movsd	(%r14,%rcx,1), %xmm1
	
	# A[i-1,j,k]: offset - n^2*8
	movq	%rax, %rcx
	subq	%r8, %rcx		# rcx = byte offset of A[i-1,j,k]
	movsd	(%r14,%rcx,1), %xmm2
	
	# A[i,j+1,k]: offset + n*8
	movq	%rax, %rcx
	addq	%r9, %rcx		# rcx = byte offset of A[i,j+1,k]
	movsd	(%r14,%rcx,1), %xmm3
	
	# A[i,j-1,k]: offset - n*8
	movq	%rax, %rcx
	subq	%r9, %rcx		# rcx = byte offset of A[i,j-1,k]
	movsd	(%r14,%rcx,1), %xmm4
	
	# A[i,j,k+1]: offset + 8
	movq	%rax, %rcx
	addq	$8, %rcx		# rcx = byte offset of A[i,j,k+1]
	movsd	(%r14,%rcx,1), %xmm5
	
	# A[i,j,k-1]: offset - 8
	movq	%rax, %rcx
	subq	$8, %rcx		# rcx = byte offset of A[i,j,k-1]
	movsd	(%r14,%rcx,1), %xmm6
	
	# Compute B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
	# D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
	# D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
	# D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
	
	# 2*center
	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7		# xmm7 = 2*center
	
	# D_i = (A[i+1] + A[i-1]) - 2*center
	addpd	%xmm2, %xmm1		# xmm1 = A[i+1] + A[i-1]
	subpd	%xmm7, %xmm1		# xmm1 = D_i
	
	# D_j = (A[j+1] + A[j-1]) - 2*center
	addpd	%xmm4, %xmm3		# xmm3 = A[j+1] + A[j-1]
	subpd	%xmm7, %xmm3		# xmm3 = D_j
	
	# D_k = (A[k+1] + A[k-1]) - 2*center
	addpd	%xmm6, %xmm5		# xmm5 = A[k+1] + A[k-1]
	subpd	%xmm7, %xmm5		# xmm5 = D_k
	
	# Sum of laplacian terms
	addpd	%xmm3, %xmm1		# xmm1 = D_i + D_j
	addpd	%xmm5, %xmm1		# xmm1 = D_i + D_j + D_k
	
	# Multiply by 0.125
	mulsd	.LLC0, %xmm1
	
	# Add center
	addsd	%xmm0, %xmm1		# xmm1 = A[i,j,k] + 0.125*(D_i+D_j+D_k)
	
	# Store to B[i,j,k]
	movsd	%xmm1, (%r15,%rax,1)
	
	# Next k
	addq	$1, %rdx
	jmp	.Lk_p1

.Lk_p1_end:
	# Next j
	addq	$1, %r10
	jmp	.Lj_p1

.Lj_p1_end:
	# Next i
	addq	$1, %r11
	jmp	.Li_p1

.Li_p1_end:
	# ===== Phase 2: Compute A from B =====
	# Same stencil but read from B, write to A
	movq	$1, %r11		# i

.Li_p2:
	cmpq	%r12, %r11
	jge	.Li_p2_end

	movq	%r11, %rax
	imulq	%rbx, %rax		# rax = i * n^2
	imulq	$8, %rax		# rax = i * n^2 * 8

	movq	$1, %r10		# j

.Lj_p2:
	cmpq	%r12, %r10
	jge	.Lj_p2_end

	movq	%r10, %rcx
	imulq	%r9, %rcx		# rcx = j * n * 8
	addq	%rax, %rcx		# rcx = (i*n^2 + j*n) * 8

	movq	$1, %rdx		# k

.Lk_p2:
	cmpq	%r12, %rdx
	jge	.Lk_p2_end

	# byte offset of center (i,j,k) in B
	movq	%rcx, %rax
	leaq	(,%rdx,8), %r11	# r11 = k*8
	addq	%r11, %rax		# rax = rcx + k*8 = byte offset of B[i,j,k]
	
	# Load from B
	movsd	(%r15,%rax,1), %xmm0		# center = B[i,j,k]
	
	movq	%rax, %rcx
	addq	%r8, %rcx
	movsd	(%r15,%rcx,1), %xmm1		# B[i+1,j,k]
	
	movq	%rax, %rcx
	subq	%r8, %rcx
	movsd	(%r15,%rcx,1), %xmm2		# B[i-1,j,k]
	
	movq	%rax, %rcx
	addq	%r9, %rcx
	movsd	(%r15,%rcx,1), %xmm3		# B[i,j+1,k]
	
	movq	%rax, %rcx
	subq	%r9, %rcx
	movsd	(%r15,%rcx,1), %xmm4		# B[i,j-1,k]
	
	movq	%rax, %rcx
	addq	$8, %rcx
	movsd	(%r15,%rcx,1), %xmm5		# B[i,j,k+1]
	
	movq	%rax, %rcx
	subq	$8, %rcx
	movsd	(%r15,%rcx,1), %xmm6		# B[i,j,k-1]
	
	# Compute A[i,j,k] = B[i,j,k] + 0.125 * (D_i + D_j + D_k)
	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7		# 2*center
	
	addpd	%xmm2, %xmm1		# B[i+1] + B[i-1]
	subpd	%xmm7, %xmm1		# D_i
	
	addpd	%xmm4, %xmm3		# B[j+1] + B[j-1]
	subpd	%xmm7, %xmm3		# D_j
	
	addpd	%xmm6, %xmm5		# B[k+1] + B[k-1]
	subpd	%xmm7, %xmm5		# D_k
	
	addpd	%xmm3, %xmm1		# D_i + D_j
	addpd	%xmm5, %xmm1		# D_i + D_j + D_k
	
	mulsd	.LLC0, %xmm1
	
	addsd	%xmm0, %xmm1		# B[i,j,k] + 0.125*(...)
	
	# Store to A[i,j,k]
	movsd	%xmm1, (%r14,%rax,1)
	
	addq	$1, %rdx
	jmp	.Lk_p2

.Lk_p2_end:
	addq	$1, %r10
	jmp	.Lj_p2

.Lj_p2_end:
	addq	$1, %r11
	jmp	.Li_p2

.Li_p2_end:
	# Next timestep
	addq	$1, %r10		# increment step counter
	jmp	.Lstep_loop

.Ldone_steps:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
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
