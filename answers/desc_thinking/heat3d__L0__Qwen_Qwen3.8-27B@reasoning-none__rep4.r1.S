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
	# rbx = n*n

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
	# Simplifies to: A[i,j,k] + 0.125*(A[i+1,j,k]+A[i-1,j,k]+A[i,j+1,k]+A[i,j-1,k]+A[i,j,k+1]+A[i,j,k-1] - 6*A[i,j,k])
	# ============================================================

	movq	$1, %rcx			# i = 1

.Li_loop_ab:
	movq	%r15, %rsi
	decq	%rsi			# rsi = n - 1
	cmpq	%rsi, %rcx		# i >= n-1?
	jge	.Li_loop_b		# done with A->B, move to B->A

	# i_offset = i * n2
	movq	%rcx, %r8
	mulq	%rbx			# r8:rDX = i * n2 (low 64 bits in rdx)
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

	# Pointers for A:
	# A[i,j,k]   = r12 + rax
	# A[i+1,j,k] = r12 + rax + n2 (rbx)
	# A[i-1,j,k] = r12 + rax - n2
	# A[i,j+1,k] = r12 + rax + n  (r15)
	# A[i,j-1,k] = r12 + rax - n
	# A[i,j,k+1] = r12 + rax + 1
	# A[i,j,k-1] = r12 + rax - 1

	# Load all values
	movsd	0(%r12,%rax), %xmm0		# A[i,j,k]
	movsd	%rbx(%r12,%rax), %xmm3		# A[i+1,j,k]
	movsd	-%rbx(%r12,%rax), %xmm4		# A[i-1,j,k]
	movsd	%r15(%r12,%rax), %xmm5		# A[i,j+1,k]
	movsd	-%r15(%r12,%rax), %xmm6		# A[i,j-1,k]
	movsd	1(%r12,%rax), %xmm7		# A[i,j,k+1]
	movsd	-1(%r12,%rax), %xmm8		# A[i,j,k-1]
	movsd	0(%r13,%rax), %xmm9		# B[i,j,k] (will be overwritten)

	# Compute:
	# x_part = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
	# y_part = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
	# z_part = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
	# result = 0.125*(x_part + y_part + z_part) + A[i,j,k]

	# x_part: xmm3 + xmm4 - 2*xmm0
	mulsd	%xmm2, %xmm0			# xmm0 = 2 * A[i,j,k] (temp)
	# Save center
	movsd	%xmm0, %xmm10
	addsd	%xmm3, %xmm4			# xmm4 = A[i+1,j,k] + A[i-1,j,k]
	subsd	%xmm10, %xmm4			# xmm4 = A[i+1,j,k] + A[i-1,j,k] - 2*A[i,j,k] = x_part

	# y_part: xmm5 + xmm6 - 2*center
	addsd	%xmm5, %xmm6			# xmm6 = A[i,j+1,k] + A[i,j-1,k]
	subsd	%xmm10, %xmm6			# xmm6 = y_part

	# z_part: xmm7 + xmm8 - 2*center
	addsd	%xmm7, %xmm8			# xmm8 = A[i,j,k+1] + A[i,j,k-1]
	subsd	%xmm10, %xmm8			# xmm8 = z_part

	# sum = x_part + y_part + z_part
	addsd	%xmm4, %xmm6			# xmm6 = x_part + y_part
	addsd	%xmm8, %xmm6			# xmm6 = x_part + y_part + z_part

	# 0.125 * sum
	mulsd	%xmm1, %xmm6			# xmm6 = 0.125 * sum

	# result = 0.125*sum + A[i,j,k]
	movsd	0(%r12,%rax), %xmm0		# reload A[i,j,k] (xmm0 was overwritten)
	addsd	%xmm6, %xmm0			# xmm0 = result

	# Store to B[i,j,k]
	movsd	%xmm0, 0(%r13,%rax)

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
	mulq	%rbx			# r8:rDX = i * n2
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
	movsd	0(%r13,%rax), %xmm0		# B[i,j,k]
	movsd	%rbx(%r13,%rax), %xmm3		# B[i+1,j,k]
	movsd	-%rbx(%r13,%rax), %xmm4		# B[i-1,j,k]
	movsd	%r15(%r13,%rax), %xmm5		# B[i,j+1,k]
	movsd	-%r15(%r13,%rax), %xmm6		# B[i,j-1,k]
	movsd	1(%r13,%rax), %xmm7		# B[i,j,k+1]
	movsd	-1(%r13,%rax), %xmm8		# B[i,j,k-1]

	# x_part = B[i+1,j,k] + B[i-1,j,k] - 2*B[i,j,k]
	mulsd	%xmm2, %xmm0			# xmm0 = 2 * B[i,j,k]
	movsd	%xmm0, %xmm10
	addsd	%xmm3, %xmm4			# xmm4 = B[i+1,j,k] + B[i-1,j,k]
	subsd	%xmm10, %xmm4			# xmm4 = x_part

	# y_part
	addsd	%xmm5, %xmm6			# xmm6 = B[i,j+1,k] + B[i,j-1,k]
	subsd	%xmm10, %xmm6			# xmm6 = y_part

	# z_part
	addsd	%xmm7, %xmm8			# xmm8 = B[i,j,k+1] + B[i,j,k-1]
	subsd	%xmm10, %xmm8			# xmm8 = z_part

	# sum
	addsd	%xmm4, %xmm6			# xmm6 = x_part + y_part
	addsd	%xmm8, %xmm6			# xmm6 = sum

	# 0.125 * sum
	mulsd	%xmm1, %xmm6

	# result = 0.125*sum + B[i,j,k]
	movsd	0(%r13,%rax), %xmm0		# reload B[i,j,k]
	addsd	%xmm6, %xmm0

	# Store to A[i,j,k]
	movsd	%xmm0, 0(%r12,%rax)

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
