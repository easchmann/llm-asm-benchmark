	.text
	.globl atax
	.type atax, @function

atax:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Save arguments to registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = x
	movq	%r8,	%rbx		# rbx = y
	movq	%r9,	%r10		# r10 = tmp

	# Row stride in bytes: n * 8
	movq	%r13, %r11
	salq	$3, %r11		# r11 = n * 8

	# n/4 and n%4
	movq	%r13, %rax
	sarq	$2, %rax
	movq	%rax, %r8		# r8 = n/4
	movq	%r13, %rax
	andq	$3, %rax
	movq	%rax, %r9		# r9 = n%4

	# --- Zero y ---
	lea	(%rbx), %rcx
	vzeroall
	movq	%r8, %rax
	jz	.Lzero_scalar_only
.Lzero_vec:
	vmovupd	%ymm0, (%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.Lzero_vec
	movq	%r9, %rax
	jz	.Lzero_done
.Lzero_rem:
	movsd	(%rcx), %xmm0
	movsd	(%xmm0), %xmm0
	addq	$8, %rcx
	decq	%rax
	jnz	.Lzero_rem
	jmp	.Lzero_done
.Lzero_scalar_only:
	lea	(%rbx), %rcx
	movq	%r13, %rax
.Lzero_scalar:
	movsd	(%rcx), %xmm0
	movsd	(%xmm0), %xmm0
	addq	$8, %rcx
	decq	%rax
	jnz	.Lzero_scalar
.Lzero_done:

	# --- Step 1: tmp = A * x ---
	# rcx will point to current row of A
	# rdx will point to current element of tmp
	# r12 is loop counter for m
	# r15 is x base
	lea	(%r14), %rcx		# A row ptr
	lea	(%r10), %rdx		# tmp ptr
	movq	%r12, %rax		# rax = m (loop counter)
	jz	.Lstep1_done
.Lstep1_outer:
	# Initialize accumulator
	vzeroall				# ymm0 = 0
	# Inner loop over j
	lea	(%r15), %rsi		# rsi = x ptr
	movq	%r8, %rax		# rax = n/4
	jz	.Lstep1_scalar
.Lstep1_vec:
	vmovupd	(%rcx), %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2
	vaddpd	%ymm2, %ymm0
	addq	$32, %rcx
	addq	$32, %rsi
	decq	%rax
	jnz	.Lstep1_vec
	movq	%r9, %rax		# rax = n%4
	jz	.Lstep1_sum
.Lstep1_rem:
	movsd	(%rcx), %xmm1
	movsd	(%rsi), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rcx
	addq	$8, %rsi
	decq	%rax
	jnz	.Lstep1_rem
.Lstep1_sum:
	# Reduce ymm0 (4 doubles) to xmm0 (scalar)
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	movhlps	%xmm0, %xmm1
	addsd	%xmm1, %xmm0
	# Store to tmp[i]
	movsd	%xmm0, (%rdx)
	addq	%r11, %rcx		# next A row
	addq	$8, %rdx			# next tmp element
	decq	%r12
	jnz	.Lstep1_outer
.Lstep1_done:

	# --- Step 2: y = A^T * tmp (row-wise) ---
	# Reset A pointer
	lea	(%r14), %rcx
	lea	(%r10), %rdx		# tmp ptr reset
	movq	%r12, %rax		# rax = m (loop counter)
	jz	.Lepilogue
.Lstep2_outer:
	# Load scalar = tmp[i]
	movsd	(%rdx), %xmm1	# xmm1 = tmp[i]
	# Check if zero (optional optimization)
	# cmp $0.0, %xmm1
	# je .Lstep2_skip_row
	# Broadcast to ymm
	vbroadcastsd	%xmm1, %ymm1	# ymm1 = [scalar, scalar, scalar, scalar]
	# Inner loop over j
	lea	(%rbx), %rsi		# rsi = y ptr (reset for each row)
	movq	%r8, %rax		# rax = n/4
	jz	.Lstep2_scalar
.Lstep2_vec:
	vmovupd	(%rcx), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm1, %ymm2	# scalar * A[i][j..j+3]
	vmovupd	(%rsi), %ymm3	# y[j..j+3]
	vaddpd	%ymm2, %ymm3	# y += ...
	vmovupd	%ymm3, (%rsi)	# store back
	addq	$32, %rcx
	addq	$32, %rsi
	decq	%rax
	jnz	.Lstep2_vec
	movq	%r9, %rax		# rax = n%4
	jz	.Lstep2_next
.Lstep2_rem:
	movsd	(%rcx), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	(%rsi), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%rsi)
	addq	$8, %rcx
	addq	$8, %rsi
	decq	%rax
	jnz	.Lstep2_rem
.Lstep2_next:
.Lstep2_skip_row:
	addq	$8, %rdx			# tmp[i+1]
	addq	%r11, %rcx			# next A row
	decq	%r12
	jnz	.Lstep2_outer

.Lepilogue:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
