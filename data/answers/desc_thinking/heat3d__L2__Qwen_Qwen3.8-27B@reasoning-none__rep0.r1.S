	.file	"heat3d.S"
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	
	# Save caller-saved registers we clobber, and set up frame
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r10
	pushq	%r8
	pushq	%r9
	pushq	%rcx
	movq	%rsp, %rbp
	
	# Save inputs
	movq	%rdi, %r13		# r13 = tsteps
	movq	%rsi, %r12		# r12 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B
	
	# Compute n^2
	movq	%r12, %rbx
	mulq	%r12			# rbx = n * n (r12 = n)
	
	# Precompute byte strides
	movq	%rbx, %r11
	imulq	$8, %r11		# r11 = n^2 * 8 bytes (stride for i)
	movq	%r12, %r10
	imulq	$8, %r10		# r10 = n * 8 bytes (stride for j)
	
	# Step loop
	movq	$0, %r8
.Lstep_loop:
	cmpq	%r13, %r8
	je	.Ldone_steps
	
	# ===== Phase 1: A -> B =====
	movq	$1, %r9		# i
.Li_p1:
	cmpq	%r12, %r9		# i < n?
	je	.Li_p1_end
	movq	%r12, %rax
	subq	$1, %rax
	cmpq	%r9, %rax
	jge	.Li_p1_end
	
	movq	$1, %rcx		# j
.Lj_p1:
	cmpq	%r12, %rcx
	movq	%r12, %rax
	subq	$1, %rax
	cmpq	%rcx, %rax
	jge	.Lj_p1_end
	
	movq	$1, %rdx		# k
.Lk_p1:
	cmpq	%r12, %rdx
	movq	%r12, %rax
	subq	$1, %rax
	cmpq	%rdx, %rax
	jge	.Lk_p1_end
	
	# Compute byte offset of (i,j,k)
	movq	%r9, %rax
	imulq	%rbx, %rax		# i * n^2
	movq	%rcx, %r8
	imulq	%r12, %r8		# j * n
	addq	%r8, %rax
	addq	%rdx, %rax
	shlq	$3, %rax		# rax = byte offset of A[i,j,k]
	
	# Save base offset
	movq	%rax, %r10
	# But we need r10 for stride... let's use a different approach
	# Let me use %r8 for saving, but %r8 is used in loop... 
	# Let me re-think register usage
	# Actually, let me just compute offsets on the fly without saving base
	# Load center
	movsd	(%r14,%rax,1), %xmm0
	
	# i+1
	movq	%rax, %r8
	addq	%r11, %r8
	movsd	(%r14,%r8,1), %xmm1
	
	# i-1
	movq	%rax, %r8
	subq	%r11, %r8
	movsd	(%r14,%r8,1), %xmm2
	
	# j+1
	movq	%rax, %r8
	addq	%r10, %r8
	movsd	(%r14,%r8,1), %xmm3
	
	# j-1
	movq	%rax, %r8
	subq	%r10, %r8
	movsd	(%r14,%r8,1), %xmm4
	
	# k+1
	movq	%rax, %r8
	addq	$8, %r8
	movsd	(%r14,%r8,1), %xmm5
	
	# k-1
	movq	%rax, %r8
	subq	$8, %r8
	movsd	(%r14,%r8,1), %xmm6
	
	# Now compute:
	# D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
	# D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
	# D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
	# result = A[i,j,k] + 0.125 * (D_i + D_j + D_k)
	
	# 2*xmm0
	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7		# xmm7 = 2*xmm0
	
	# D_i = xmm1 - xmm7 + xmm2
	subpd	%xmm7, %xmm1		# xmm1 = A[i+1,j,k] - 2*center
	addpd	%xmm2, %xmm1		# xmm1 = D_i
	
	# D_j = xmm3 - xmm7 + xmm4
	subpd	%xmm7, %xmm3
	addpd	%xmm4, %xmm3		# xmm3 = D_j
	
	# D_k = xmm5 - xmm7 + xmm6
	subpd	%xmm7, %xmm5
	addpd	%xmm6, %xmm5		# xmm5 = D_k
	
	# Sum = D_i + D_j + D_k
	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1
	
	# Multiply by 0.125
	mulsd	.LLC0, %xmm1
	
	# Result = center + 0.125 * sum
	addsd	%xmm0, %xmm1
	
	# Store to B[i,j,k]
	movsd	%xmm1, (%r15,%rax,1)
	
	# Next k
	addq	$1, %rdx
	jmp	.Lk_p1
.Lk_p1_end:
	# Next j
	addq	$1, %rcx
	jmp	.Lj_p1
.Lj_p1_end:
	# Next i
	addq	$1, %r9
	jmp	.Li_p1
.Li_p1_end:
	
	# ===== Phase 2: B -> A =====
	movq	$1, %r9
.Li_p2:
	cmpq	%r12, %r9
	je	.Li_p2_end
	movq	%r12, %rax
	subq	$1, %rax
	cmpq	%r9, %rax
	jge	.Li_p2_end
	
	movq	$1, %rcx
.Lj_p2:
	cmpq	%r12, %rcx
	movq	%r12, %rax
	subq	$1, %rax
	cmpq	%rcx, %rax
	jge	.Lj_p2_end
	
	movq	$1, %rdx
.Lk_p2:
	cmpq	%r12, %rdx
	movq	%r12, %rax
	subq	$1, %rax
	cmpq	%rdx, %rax
	jge	.Lk_p2_end
	
	# Compute byte offset of (i,j,k)
	movq	%r9, %rax
	imulq	%rbx, %rax		# i * n^2
	movq	%rcx, %r8
	imulq	%r12, %r8		# j * n
	addq	%r8, %rax
	addq	%rdx, %rax
	shlq	$3, %rax		# rax = byte offset of B[i,j,k]
	
	# Load center from B
	movsd	(%r15,%rax,1), %xmm0
	
	# i+1
	movq	%rax, %r8
	addq	%r11, %r8
	movsd	(%r15,%r8,1), %xmm1
	
	# i-1
	movq	%rax, %r8
	subq	%r11, %r8
	movsd	(%r15,%r8,1), %xmm2
	
	# j+1
	movq	%rax, %r8
	addq	%r10, %r8
	movsd	(%r15,%r8,1), %xmm3
	
	# j-1
	movq	%rax, %r8
	subq	%r10, %r8
	movsd	(%r15,%r8,1), %xmm4
	
	# k+1
	movq	%rax, %r8
	addq	$8, %r8
	movsd	(%r15,%r8,1), %xmm5
	
	# k-1
	movq	%rax, %r8
	subq	$8, %r8
	movsd	(%r15,%r8,1), %xmm6
	
	# Compute same stencil
	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7		# xmm7 = 2*xmm0
	
	subpd	%xmm7, %xmm1		# D_i
	addpd	%xmm2, %xmm1
	
	subpd	%xmm7, %xmm3		# D_j
	addpd	%xmm4, %xmm3
	
	subpd	%xmm7, %xmm5		# D_k
	addpd	%xmm6, %xmm5
	
	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1
	
	mulsd	.LLC0, %xmm1
	addsd	%xmm0, %xmm1
	
	# Store to A[i,j,k]
	movsd	%xmm1, (%r14,%rax,1)
	
	# Next k
	addq	$1, %rdx
	jmp	.Lk_p2
.Lk_p2_end:
	addq	$1, %rcx
	jmp	.Lj_p2
.Lj_p2_end:
	addq	$1, %r9
	jmp	.Li_p2
.Li_p2_end:
	
	# Next step
	addq	$1, %r8
	jmp	.Lstep_loop

.Ldone_steps:
	popq	%rcx
	popq	%r9
	popq	%r8
	popq	%r10
	popq	%r11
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
