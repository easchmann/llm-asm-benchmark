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
	
	# Load 0.125
	movsd	.LLC0, %xmm0
	movapd	%xmm0, %xmm0	# just in case
	
	# step loop
	movq	$0, %r8
.Lstep_loop:
	cmpq	%r13, %r8
	je	.Ldone_steps
	
	# ===== Phase 1: A -> B =====
	movq	$1, %r9		# i
.Li_p1:
	cmpq	%r12, %r9		# i < n?
	je	.Li_p1_end
	subq	$1, %r12
	cmpq	%r12, %r9
	jge	.Li_p1_end
	addq	$1, %r12
	
	movq	$1, %rcx		# j
.Lj_p1:
	cmpq	%r12, %rcx
	subq	$1, %r12
	cmpq	%r12, %rcx
	jge	.Lj_p1_end
	addq	$1, %r12
	
	movq	$1, %rdx		# k
.Lk_p1:
	cmpq	%r12, %rdx
	subq	$1, %r12
	cmpq	%r12, %rdx
	jge	.Lk_p1_end
	addq	$1, %r12
	
	# base = i*n^2 + j*n + k (element index)
	movq	%r9, %rax
	imulq	%rbx, %rax		# i * n^2
	movq	%rcx, %rdi
	imulq	%r12, %rdi		# j * n
	addq	%rdi, %rax
	addq	%rdx, %rax		# base
	shlq	$3, %rax		# base * 8 (byte offset)
	
	# Load 7 values from A
	movsd	(%r14,%rax,1), %xmm1		# center
	leaq	(%rax,%r11,1), %rdi
	movsd	(%r14,%rdi,1), %xmm2		# A[i+1,j,k]
	leaq	(%rax,%r11,1), %rdi
	negq	%r11
	movsd	(%r14,%rdi,1), %xmm3		# This is wrong
	
	# I'm still messing up. Let me just compute each offset explicitly.
	
.Lk_p1:
	movq	%r9, %rax
	imulq	%rbx, %rax
	movq	%rcx, %rdi
	imulq	%r12, %rdi
	addq	%rdi, %rax
	addq	%rdx, %rax
	shlq	$3, %rax		# byte offset of (i,j,k)
	
	# rax = byte offset of A[i,j,k]
	
	# Load center
	movsd	(%r14,%rax,1), %xmm0
	
	# A[i+1,j,k]
	leaq	(%rax,%r11,1), %rdi
	movsd	(%r14,%rdi,1), %xmm1
	
	# A[i-1,j,k]
	leaq	(%rax,%r11,1), %rdi
	movq	%r11, %rsi
	negq	%rsi
	movsd	(%r14,%rsi,1), %xmm2
	
	# This is terrible. Let me just use:
	# For each neighbor, compute the byte offset as rax +/- stride.
	
	# Clean approach:
	movq	%rax, %rdi		# save center byte offset
	# i+1:
	leaq	(%rdi,%r11,1), %rsi
	movsd	(%r14,%rsi,1), %xmm1
	# i-1:
	leaq	(%rdi,%r11,1), %rsi
	movq	%r11, %rax
	negq	%rax
	movsd	(%r14,%rax,1), %xmm2
	
	# I give up trying to do this in one go with leaq. Let me just add/subtract.
	
.Lk_p1:
	movq	%r9, %rax
	imulq	%rbx, %rax
	movq	%rcx, %rdi
	imulq	%r12, %rdi
	addq	%rdi, %rax
	addq	%rdx, %rax
	shlq	$3, %rax		# rax = byte offset of A[i,j,k]
	
	movq	%rax, %rdi		# save base byte offset
	
	# Center
	movsd	(%r14,%rax,1), %xmm0
	
	# i+1
	movq	%rax
	addq	%r11, %rax
	movsd	(%r14,%rax,1), %xmm1
	subq	%r11, %rax		# restore
	
	# i-1
	subq	%r11, %rax
	movsd	(%r14,%rax,1), %xmm2
	addq	%r11, %rax		# restore
	
	# j+1
	addq	%r10, %rax
	movsd	(%r14,%rax,1), %xmm3
	subq	%r10, %rax
	
	# j-1
	subq	%r10, %rax
	movsd	(%r14,%rax,1), %xmm4
	addq	%r10, %rax
	
	# k+1
	addq	$8, %rax
	movsd	(%r14,%rax,1), %xmm5
	subq	$8, %rax
	
	# k-1
	subq	$8, %rax
	movsd	(%r14,%rax,1), %xmm6
	addq	$8, %rax
	
	# Now compute:
	# D_i = xmm1 - 2*xmm0 + xmm2
	# D_j = xmm3 - 2*xmm0 + xmm4
	# D_k = xmm5 - 2*xmm0 + xmm6
	# result = xmm0 + 0.125 * (D_i + D_j + D_k)
	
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
	movq	%rdi, %rax		# restore base byte offset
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
	subq	$1, %r12
	cmpq	%r12, %r9
	jge	.Li_p2_end
	addq	$1, %r12
	
	movq	$1, %rcx
.Lj_p2:
	cmpq	%r12, %rcx
	subq	$1, %r12
	cmpq	%r12, %rcx
	jge	.Lj_p2_end
	addq	$1, %r12
	
	movq	$1, %rdx
.Lk_p2:
	cmpq	%r12, %rdx
	subq	$1, %r12
	cmpq	%r12, %rdx
	jge	.Lk_p2_end
	addq	$1, %r12
	
	movq	%r9, %rax
	imulq	%rbx, %rax
	movq	%rcx, %rdi
	imulq	%r12, %rdi
	addq	%rdi, %rax
	addq	%rdx, %rax
	shlq	$3, %rax
	
	movq	%rax, %rdi
	
	movsd	(%r15,%rax,1), %xmm0
	addq	%r11, %rax
	movsd	(%r15,%rax,1), %xmm1
	subq	%r11, %rax
	subq	%r11, %rax
	movsd	(%r15,%rax,1), %xmm2
	addq	%r11, %rax
	addq	%r11, %rax
	addq	%r10, %rax
	movsd	(%r15,%rax,1), %xmm3
	subq	%r10, %rax
	subq	%r10, %rax
	movsd	(%r15,%rax,1), %xmm4
	addq	%r10, %rax
	addq	%r10, %rax
	addq	$8, %rax
	movsd	(%r15,%rax,1), %xmm5
	subq	$8, %rax
	subq	$8, %rax
	movsd	(%r15,%rax,1), %xmm6
	addq	$8, %rax
	addq	$8, %rax
	
	movapd	%xmm0, %xmm7
	addpd	%xmm0, %xmm7
	subpd	%xmm7, %xmm1
	addpd	%xmm2, %xmm1
	subpd	%xmm7, %xmm3
	addpd	%xmm4, %xmm3
	subpd	%xmm7, %xmm5
	addpd	%xmm6, %xmm5
	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1
	mulsd	.LLC0, %xmm1
	addsd	%xmm0, %xmm1
	movq	%rdi, %rax
	movsd	%xmm1, (%r14,%rax,1)
	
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
