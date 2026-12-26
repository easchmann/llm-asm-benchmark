	.text
	.globl jacobi1d
	.type jacobi1d, @function

	# Constant: 1.0/3.0
	.section .rodata
	.align 16
.Lconst_inv3:
	.double 0.333333333333333314829616256247	# 1.0/3.0

	.text
jacobi1d:
	# System V calling convention:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = pointer to A
	# %rcx = pointer to B

	# Move arguments to working registers
	movq	%rdx, %r8		# %r8 = A pointer
	movq	%rcx, %r9		# %r9 = B pointer
	movq	%rsi, %rax		# %rax = n
	movq	%rdi, %rcx		# %rcx = tsteps

	# Compute M = n - 2, the number of interior elements to update
	# Elements i = 1, 2, ..., n-2
	# Count = n-2
	movq	%rax, %r10
	subq	$2, %r10		# %r10 = M = n-2

	# Outer loop: for t = 0 to tsteps-1
	movq	$0, %r11		# %r11 = t

.Louter_loop:
	cmpq	%rcx, %r11
	jge	.Ldone_outer

	# ===== Inner loop 1: Compute B[1..n-2] from A =====
	# Process 2 elements at a time when possible
	movq	$1, %rdi		# %rdi = i
	movq	%r10, %rsi		# %rsi = M (remaining count)

.Lvec_loop_B:
	# Process 2 elements while at least 2 remain
	cmpq	$2, %rsi
	jl	.Lscalar_loop_B

	# Process i and i+1
	# For B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	# For B[i+1] = (A[i] + A[i+1] + A[i+2]) / 3

	# Load A[i-1], A[i], A[i+1], A[i+2]
	# Address of A[i-1] = %r8 + 8*(i-1) = %r8 + 8*i - 8
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	-8(%r8, %rdx), %rdx	# %rdx = &A[i-1]

	# Load four consecutive doubles
	movapd	(%rdx), %xmm0		# xmm0 = [A[i-1], A[i]]
	movapd	16(%rdx), %xmm1		# xmm1 = [A[i+1], A[i+2]]

	# Compute sum0 = A[i-1] + A[i] + A[i+1]
	# Compute sum1 = A[i] + A[i+1] + A[i+2]

	# sum0 = A[i-1] + (A[i] + A[i+1])
	# sum1 = (A[i] + A[i+1]) + A[i+2]

	# First compute mid = A[i] + A[i+1]
	# A[i] is in xmm0[1] (high lane), A[i+1] is in xmm1[0] (low lane)

	# Extract A[i] from xmm0 high lane
	movapd	%xmm0, %xmm2
	shufpd	$0x1, %xmm2, %xmm2	# xmm2 = [A[i], A[i]]
	movlpd	%xmm2, %xmm2		# xmm2[0] = A[i]

	# Extract A[i+1] from xmm1 low lane
	movapd	%xmm1, %xmm3
	movlpd	%xmm3, %xmm3		# xmm3[0] = A[i+1]

	addsd	%xmm3, %xmm2		# xmm2[0] = A[i] + A[i+1]

	# sum0 = A[i-1] + mid
	movapd	%xmm0, %xmm4
	movlpd	%xmm4, %xmm4		# xmm4[0] = A[i-1]
	addsd	%xmm2, %xmm4		# xmm4[0] = A[i-1] + A[i] + A[i+1]

	# sum1 = mid + A[i+2]
	movapd	%xmm1, %xmm5
	shufpd	$0x1, %xmm5, %xmm5	# xmm5 = [A[i+2], A[i+2]]
	movlpd	%xmm5, %xmm5		# xmm5[0] = A[i+2]
	addsd	%xmm2, %xmm5		# xmm5[0] = A[i] + A[i+1] + A[i+2]

	# Address of B[i] = %r9 + 8*i
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx	# %rdx = &B[i]

	# Store sum0/3 and sum1/3
	mulsd	.Lconst_inv3(%rip), %xmm4
	mulsd	.Lconst_inv3(%rip), %xmm5

	movsd	%xmm4, (%rdx)
	movsd	%xmm5, 8(%rdx)

	# Update counters
	addq	$2, %rdi
	subq	$2, %rsi
	jmp	.Lvec_loop_B

.Lscalar_loop_B:
	# Process remaining 1 element if any
	cmpq	$0, %rsi
	jle	.Ldone_B

	# Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx	# %rdx = &A[i]

	movsd	-8(%rdx), %xmm0
	movsd	(%rdx), %xmm1
	movsd	8(%rdx), %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	.Lconst_inv3(%rip), %xmm0

	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx
	movsd	%xmm0, (%rdx)

.Ldone_B:
	# ===== Inner loop 2: Compute A[1..n-2] from B =====
	movq	$1, %rdi
	movq	%r10, %rsi

.Lvec_loop_A:
	cmpq	$2, %rsi
	jl	.Lscalar_loop_A

	# For A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	# For A[i+1] = (B[i] + B[i+1] + B[i+2]) / 3

	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	-8(%r9, %rdx), %rdx	# %rdx = &B[i-1]

	movapd	(%rdx), %xmm0		# xmm0 = [B[i-1], B[i]]
	movapd	16(%rdx), %xmm1		# xmm1 = [B[i+1], B[i+2]]

	# mid = B[i] + B[i+1]
	movapd	%xmm0, %xmm2
	shufpd	$0x1, %xmm2, %xmm2	# xmm2 = [B[i], B[i]]
	movlpd	%xmm2, %xmm2		# xmm2[0] = B[i]

	movapd	%xmm1, %xmm3
	movlpd	%xmm3, %xmm3		# xmm3[0] = B[i+1]

	addsd	%xmm3, %xmm2		# xmm2[0] = B[i] + B[i+1]

	# sum0 = B[i-1] + mid
	movapd	%xmm0, %xmm4
	movlpd	%xmm4, %xmm4		# xmm4[0] = B[i-1]
	addsd	%xmm2, %xmm4		# xmm4[0] = B[i-1] + B[i] + B[i+1]

	# sum1 = mid + B[i+2]
	movapd	%xmm1, %xmm5
	shufpd	$0x1, %xmm5, %xmm5	# xmm5 = [B[i+2], B[i+2]]
	movlpd	%xmm5, %xmm5		# xmm5[0] = B[i+2]
	addsd	%xmm2, %xmm5		# xmm5[0] = B[i] + B[i+1] + B[i+2]

	# Address of A[i] = %r8 + 8*i
	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx

	mulsd	.Lconst_inv3(%rip), %xmm4
	mulsd	.Lconst_inv3(%rip), %xmm5

	movsd	%xmm4, (%rdx)
	movsd	%xmm5, 8(%rdx)

	addq	$2, %rdi
	subq	$2, %rsi
	jmp	.Lvec_loop_A

.Lscalar_loop_A:
	cmpq	$0, %rsi
	jle	.Ldone_A

	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r9, %rdx), %rdx	# %rdx = &B[i]

	movsd	-8(%rdx), %xmm0
	movsd	(%rdx), %xmm1
	movsd	8(%rdx), %xmm2

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	mulsd	.Lconst_inv3(%rip), %xmm0

	movq	%rdi, %rdx
	salq	$3, %rdx
	leaq	(%r8, %rdx), %rdx
	movsd	%xmm0, (%rdx)

.Ldone_A:
	# End of outer loop iteration
	incq	%r11
	jmp	.Louter_loop

.Ldone_outer:
	ret

	.size jacobi1d, .-jacobi1d
	.section .note.GNU-stack, "", @progbits
