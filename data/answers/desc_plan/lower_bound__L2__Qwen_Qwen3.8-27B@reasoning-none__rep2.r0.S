	.file	"lower_bound.s"
	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# Arguments (System V):
	#   rdi = n
	#   rsi = sorted
	#   rdx = q
	#   rcx = keys
	#   r8  = idx

	# Save callee-saved registers
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Move arguments to callee-saved registers
	movq	%rdi, %r11      # r11 = n
	movq	%rsi, %r12      # r12 = sorted
	movq	%rdx, %r13      # r13 = q (remaining)
	movq	%rcx, %r14      # r14 = keys pointer
	movq	%r8,  %r15      # r15 = idx pointer

	# If q == 0, just return (problem says q >= 1, but be safe)
	cmpq	$0, %r13
	jle	.Ldone

	# Main loop: process 4 keys at a time
.Lvec_loop:
	cmpq	$4, %r13
	jl	.Lscalar_tail

	# Load 4 keys into ymm0 (unaligned is fine, but we use vmovdqu for safety)
	vmovdqu	(%r14), %ymm0

	# Extract key 0 (lane 0) into rax
	vmovq	%ymm0, %rax

	# Binary search for rax in sorted[0..n-1]
	# low = 0, high = n
	movq	$0, %rbx
	movq	%r11, %rcx
	.Lsearch_0:
	cmpq	%rcx, %rbx
	jge	.Lsearch_0_done
	# mid = (low + high) / 2
	leaq	(%rbx, %rcx), %rdx
	sarq	$1, %rdx
	# val = sorted[mid]
	movq	(%r12, %rdx, 8), %rdi
	cmpq	%rax, %rdi
	jl	.Lsearch_0_low
	# sorted[mid] >= key: high = mid
	movq	%rdx, %rcx
	jmp	.Lsearch_0
	.Lsearch_0_low:
	# sorted[mid] < key: low = mid + 1
	addq	$1, %rdx
	movq	%rdx, %rbx
	jmp	.Lsearch_0
	.Lsearch_0_done:
	# Result for key 0 is in rbx
	movq	%rbx, %r9

	# Extract key 1 (lane 1) into rbx
	vpermq	$0x10, %ymm0, %ymm1
	vmovq	%ymm1, %rbx

	# Binary search for rbx (key 1)
	movq	$0, %rax
	movq	%r11, %rcx
	.Lsearch_1:
	cmpq	%rcx, %rax
	jge	.Lsearch_1_done
	leaq	(%rax, %rcx), %rdx
	sarq	$1, %rdx
	movq	(%r12, %rdx, 8), %rdi
	cmpq	%rbx, %rdi
	jl	.Lsearch_1_low
	movq	%rdx, %rcx
	jmp	.Lsearch_1
	.Lsearch_1_low:
	addq	$1, %rdx
	movq	%rdx, %rax
	jmp	.Lsearch_1
	.Lsearch_1_done:
	movq	%rax, %r10

	# Extract key 2 (lane 2) into rax
	vpermq	$0x21, %ymm0, %ymm2
	vmovq	%ymm2, %rax

	# Binary search for rax (key 2)
	movq	$0, %rbx
	movq	%r11, %rcx
	.Lsearch_2:
	cmpq	%rcx, %rbx
	jge	.Lsearch_2_done
	leaq	(%rbx, %rcx), %rdx
	sarq	$1, %rdx
	movq	(%r12, %rdx, 8), %rdi
	cmpq	%rax, %rdi
	jl	.Lsearch_2_low
	movq	%rdx, %rcx
	jmp	.Lsearch_2
	.Lsearch_2_low:
	addq	$1, %rdx
	movq	%rdx, %rbx
	jmp	.Lsearch_2
	.Lsearch_2_done:
	movq	%rbx, %r8

	# Extract key 3 (lane 3) into rbx
	vpermq	$0x32, %ymm0, %ymm3
	vmovq	%ymm3, %rbx

	# Binary search for rbx (key 3)
	movq	$0, %rax
	movq	%r11, %rcx
	.Lsearch_3:
	cmpq	%rcx, %rax
	jge	.Lsearch_3_done
	leaq	(%rax, %rcx), %rdx
	sarq	$1, %rdx
	movq	(%r12, %rdx, 8), %rdi
	cmpq	%rbx, %rdi
	jl	.Lsearch_3_low
	movq	%rdx, %rcx
	jmp	.Lsearch_3
	.Lsearch_3_low:
	addq	$1, %rdx
	movq	%rdx, %rax
	jmp	.Lsearch_3
	.Lsearch_3_done:
	movq	%rax, %rdi

	# Pack results into ymm1 and store to idx
	# r9 = idx0, r10 = idx1, r8 = idx2, rdi = idx3
	vmovq	%r9, %xmm1
	vmovq	%r10, %xmm2
	vpunpcklq	%xmm2, %xmm1, %xmm1
	vmovq	%r8, %xmm3
	vmovq	%rdi, %xmm4
	vpunpcklq	%xmm4, %xmm3, %xmm3
	vmovdqu	%xmm1, %ymm1
	vmovdqu	%xmm3, %xmm2
	vinserti128	$1, %xmm2, %ymm1, %ymm1
	vmovdqu	%ymm1, (%r15)

	# Advance pointers and count
	addq	$32, %r14
	addq	$32, %r15
	subq	$4, %r13
	jmp	.Lvec_loop

.Lscalar_tail:
	cmpq	$0, %r13
	je	.Ldone

.Lscalar_loop:
	cmpq	$0, %r13
	je	.Ldone

	# Load key
	movq	(%r14), %rax

	# Binary search
	movq	$0, %rbx
	movq	%r11, %rcx
	.Lsearch_scalar:
	cmpq	%rcx, %rbx
	jge	.Lsearch_scalar_done
	leaq	(%rbx, %rcx), %rdx
	sarq	$1, %rdx
	movq	(%r12, %rdx, 8), %rdi
	cmpq	%rax, %rdi
	jl	.Lsearch_scalar_low
	movq	%rdx, %rcx
	jmp	.Lsearch_scalar
	.Lsearch_scalar_low:
	addq	$1, %rdx
	movq	%rdx, %rbx
	jmp	.Lsearch_scalar
	.Lsearch_scalar_done:

	# Store result
	movq	%rbx, (%r15)

	addq	$8, %r14
	addq	$8, %r15
	decq	%r13
	jmp	.Lscalar_loop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
