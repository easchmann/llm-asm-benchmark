	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4
heat3d:
	.cfi_startproc
	pushq	%rbp
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %rbp, 0
	pushq	%rbx
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %rbx, 0
	pushq	%r12
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r12, 0
	pushq	%r13
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r13, 0
	pushq	%r14
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r14, 0
	pushq	%r15
	.cfi_adjust_cfa_offset 8
	.cfi_rel_offset %r15, 0

	# Arguments:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	movq	%rdi, %r14		# r14 = tsteps
	movq	%rsi, %r15		# r15 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Compute n2 = n * n
	movq	%r15, %rbx
	mulq	%r15
	# rbx = n*n (since n < 2^32, this fits in 64 bits)

	# Load constants into XMM registers
	movsd	.LC_0_125, %xmm1	# 0.125
	movsd	.LC_2_0, %xmm2		# 2.0

	# t = 0
	movq	$0, %rax

.Lt_loop:
	cmpq	%r14, %rax		# t >= tsteps?
	jge	.Ldone

	# ============================================================
	# First half: update B from A
	# B[i,j,k] = 0.125*(A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
	#          + 0.125*(A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
	#          + 0.125*(A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
	#          + A[i,j,k]
	# ============================================================

	movq	$1, %rcx			# i = 1

.Li_loop_ab:
	movq	%r15, %rsi
	decq	%rsi			# rsi = n - 1
	cmpq	%rsi, %rcx		# i >= n-1?
	jge	.Li_loop_b		# done with A->B, move to B->A

	# i_offset = i * n2
	movq	%rcx, %r8
	mulq	%rbx			# rdx:r8 = i * n2 (low 64 bits in rdx)
	movq	%rdx, %r9		# r9 = i * n2

	movq	$1, %rdx			# j = 1

.Lj_loop_ab:
	movq	%r15, %r10
	decq	%r10			# r10 = n - 1
	cmpq	%r10, %rdx		# j >= n-1?
	jge	.Li_loop_ab_next

	# j_offset = j * n
	movq	%rdx, %r11
	imulq	%r15, %r11		# r11 = j * n

	# base_i_j = r9 + r11  (i*n2 + j*n)
	addq	%r11, %r9		# r9 = i*n2 + j*n

	movq	$1, %r8			# k = 1

.Lk_loop_ab:
	movq	%r15, %r10
	decq	%r10			# r10 = n - 1
	cmpq	%r10, %r8		# k >= n-1?
	jge	.Lj_loop_ab_next

	# base = i*n2 + j*n + k = r9 + r8
	movq	%r9, %rax
	addq	%r8, %rax		# rax = base offset for A[i,j,k]

	# Compute offsets for neighbors
	movq	%rbx, %r11		# r11 = n2
	addq	%rbx, %r11		# no, just use rbx directly

	# Load all values
	movsd	(%r12,%rax), %xmm0			# A[i,j,k]
	lea	%rbx(%rax), %r11			# r11 = rax + n2
	movsd	(%r12,%r11), %xmm3		# A[i+1,j,k]
	subq	%rbx, %r11			# r11 = rax - n2
	movsd	(%r12,%r11), %xmm4		# A[i-1,j,k]
	addq	%r15, %r11			# r11 = rax - n2 + n... this is getting messy
	# Let me redo this more carefully

	# I'll just compute each pointer offset explicitly
	movq	%rax, %r11			# save base
	movsd	(%r12,%r11), %xmm0		# A[i,j,k]

	# A[i+1,j,k]: offset = base + n2
	movq	%rbx, %r10
	addq	%r10, %r11
	movsd	(%r12,%r11), %xmm3		# A[i+1,j,k]

	# A[i-1,j,k]: offset = base - n2
	movq	%rax, %r11
	subq	%rbx, %r11
	movsd	(%r12,%r11), %xmm4		# A[i-1,j,k]

	# A[i,j+1,k]: offset = base + n
	movq	%rax, %r11
	addq	%r15, %r11
	movsd	(%r12,%r11), %xmm5		# A[i,j+1,k]

	# A[i,j-1,k]: offset = base - n
	movq	%rax, %r11
	subq	%r15, %r11
	movsd	(%r12,%r11), %xmm6		# A[i,j-1,k]

	# A[i,j,k+1]: offset = base + 1 (element, so +8 bytes)
	movq	%rax, %r11
	addq	$1, %r11
	movsd	(%r12,%r11), %xmm7		# A[i,j,k+1]

	# A[i,j,k-1]: offset = base - 1 (element, so -8 bytes)
	movq	%rax, %r11
	subq	$1, %r11
	movsd	(%r12,%r11), %xmm8		# A[i,j,k-1]

	# Compute:
	# x_part = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k]
	# y_part = A[i,j+1,k] + A[i,j-1,k] - 2*A[i,j,k]
	# z_part = A[i,j,k+1] + A[i,j,k-1] - 2*A[i,j,k]
	# result = 0.125*(x_part + y_part + z_part) + A[i,j,k]

	# Compute 2 * A[i,j,k]
	movsd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10		# xmm10 = 2 * A[i,j,k]

	# x_part
	addsd	%xmm3, %xmm4		# xmm4 = A[i+1,j,k] + A[i-1,j,k]
	subsd	%xmm10, %xmm4		# xmm4 = x_part

	# y_part
	addsd	%xmm5, %xmm6		# xmm6 = A[i,j+1,k] + A[i,j-1,k]
	subsd	%xmm10, %xmm6		# xmm6 = y_part

	# z_part
	addsd	%xmm7, %xmm8		# xmm8 = A[i,j,k+1] + A[i,j,k-1]
	subsd	%xmm10, %xmm8		# xmm8 = z_part

	# sum = x_part + y_part + z_part
	addsd	%xmm4, %xmm6		# xmm6 = x_part + y_part
	addsd	%xmm8, %xmm6		# xmm6 = sum

	# 0.125 * sum
	mulsd	%xmm1, %xmm6		# xmm6 = 0.125 * sum

	# result = 0.125*sum + A[i,j,k]
	addsd	%xmm0, %xmm6		# xmm6 = result

	# Store to B[i,j,k]
	movsd	%xmm6, (%r13,%rax)

	# k++
	addq	$1, %r8
	jmp	.Lk_loop_ab

.Lj_loop_ab_next:
	addq	$1, %rdx		# j++
	jmp	.Lj_loop_ab

.Li_loop_ab_next:
	addq	$1, %rcx		# i++
	jmp	.Li_loop_ab

	# ============================================================
	# Second half: update A from B
	# A[i,j,k] = 0.125*(B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k])
	#          + 0.125*(B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k])
	#          + 0.125*(B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1])
	#          + B[i,j,k]
	# ============================================================

.Li_loop_b:
	movq	$1, %rcx			# i = 1

.Li_loop_ba:
	movq	%r15, %rsi
	decq	%rsi			# rsi = n - 1
	cmpq	%rsi, %rcx		# i >= n-1?
	jge	.Lt_loop_next

	# i_offset = i * n2
	movq	%rcx, %r8
	mulq	%rbx			# rdx:r8 = i * n2
	movq	%rdx, %r9		# r9 = i * n2

	movq	$1, %rdx			# j = 1

.Lj_loop_ba:
	movq	%r15, %r10
	decq	%r10			# r10 = n - 1
	cmpq	%r10, %rdx		# j >= n-1?
	jge	.Li_loop_ba_next

	# j_offset = j * n
	movq	%rdx, %r11
	imulq	%r15, %r11		# r11 = j * n

	addq	%r11, %r9		# r9 = i*n2 + j*n

	movq	$1, %r8			# k = 1

.Lk_loop_ba:
	movq	%r15, %r10
	decq	%r10			# r10 = n - 1
	cmpq	%r10, %r8		# k >= n-1?
	jge	.Lj_loop_ba_next

	# base = i*n2 + j*n + k
	movq	%r9, %rax
	addq	%r8, %rax		# rax = base offset for B[i,j,k]

	# Load all B values
	movq	%rax, %r11
	movsd	(%r13,%r11), %xmm0		# B[i,j,k]

	# B[i+1,j,k]: offset = base + n2
	movq	%rbx, %r10
	addq	%r10, %r11
	movsd	(%r13,%r11), %xmm3		# B[i+1,j,k]

	# B[i-1,j,k]: offset = base - n2
	movq	%rax, %r11
	subq	%rbx, %r11
	movsd	(%r13,%r11), %xmm4		# B[i-1,j,k]

	# B[i,j+1,k]: offset = base + n
	movq	%rax, %r11
	addq	%r15, %r11
	movsd	(%r13,%r11), %xmm5		# B[i,j+1,k]

	# B[i,j-1,k]: offset = base - n
	movq	%rax, %r11
	subq	%r15, %r11
	movsd	(%r13,%r11), %xmm6		# B[i,j-1,k]

	# B[i,j,k+1]: offset = base + 1
	movq	%rax, %r11
	addq	$1, %r11
	movsd	(%r13,%r11), %xmm7		# B[i,j,k+1]

	# B[i,j,k-1]: offset = base - 1
	movq	%rax, %r11
	subq	$1, %r11
	movsd	(%r13,%r11), %xmm8		# B[i,j,k-1]

	# Compute
	movsd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10		# xmm10 = 2 * B[i,j,k]

	# x_part
	addsd	%xmm3, %xmm4		# xmm4 = B[i+1,j,k] + B[i-1,j,k]
	subsd	%xmm10, %xmm4		# xmm4 = x_part

	# y_part
	addsd	%xmm5, %xmm6		# xmm6 = B[i,j+1,k] + B[i,j-1,k]
	subsd	%xmm10, %xmm6		# xmm6 = y_part

	# z_part
	addsd	%xmm7, %xmm8		# xmm8 = B[i,j,k+1] + B[i,j,k-1]
	subsd	%xmm10, %xmm8		# xmm8 = z_part

	# sum
	addsd	%xmm4, %xmm6		# xmm6 = x_part + y_part
	addsd	%xmm8, %xmm6		# xmm6 = sum

	# 0.125 * sum
	mulsd	%xmm1, %xmm6		# xmm6 = 0.125 * sum

	# result
	addsd	%xmm0, %xmm6		# xmm6 = result

	# Store to A[i,j,k]
	movsd	%xmm6, (%r12,%rax)

	# k++
	addq	$1, %r8
	jmp	.Lk_loop_ba

.Lj_loop_ba_next:
	addq	$1, %rdx		# j++
	jmp	.Lj_loop_ba

.Li_loop_ba_next:
	addq	$1, %rcx		# i++
	jmp	.Li_loop_ba

.Lt_loop_next:
	addq	$1, %rax		# t++
	jmp	.Lt_loop

.Ldone:
	# Restore registers
	popq	%r15
	.cfi_adjust_cfa_offset -8
	popq	%r14
	.cfi_adjust_cfa_offset -8
	popq	%r13
	.cfi_adjust_cfa_offset -8
	popq	%r12
	.cfi_adjust_cfa_offset -8
	popq	%rbx
	.cfi_adjust_cfa_offset -8
	popq	%rbp
	.cfi_adjust_cfa_offset -8
	ret
	.cfi_endproc

	.size	heat3d, .-heat3d

	.section	.rodata
.LC_0_125:
	.double	0.125
.LC_2_0:
	.double	2.0
	.text

	.section .note.GNU-stack,"",@progbits
