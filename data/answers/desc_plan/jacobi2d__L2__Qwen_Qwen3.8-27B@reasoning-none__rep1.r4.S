	.section .text
	.globl jacobi2d
	.type jacobi2d, @function

jacobi2d:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq %rdi, %r11        # save tsteps
	cmpq $3, %rsi
	jl  .Ldone
	cmpq $0, %r11
	jle .Ldone

	# row_stride_bytes = n * 8
	movq %rsi, %rbx
	shlq $3, %rbx

	# Load constant 0.2 into xmm0, broadcast to ymm0
	movsd .Lzero_dot_two, %xmm0
	vbroadcastsd %xmm0, %ymm0

	# Precompute interior bounds
	# n-2 is the last interior index (1-indexed), so interior size is n-2
	# Vector count = (n-2) / 4
	movq %rsi, %rax
	subq $2, %rax
	shrq $2, %rax
	movq %rax, %r10       # r10 = vec_count

	# j upper bound exclusive for vector loop: 1 + 4*vec_count
	leaq (%rax,4), %r10
	addq $1, %r10

.Ltime_loop:
	testq %r11, %r11
	jle .Ldone

	# ---- Pass 1: A -> B ----
	movq $1, %r12          # i = 1
	leaq (%rdx,%rbx), %r14   # r14 = A + 1*stride (source row base)
	leaq (%rcx,%rbx), %r15   # r15 = B + 1*stride (dest row base)

.Lp1_row:
	# Check if i < n-1 (i.e., i <= n-2)
	cmpq %r10, %r12
	# Wait, r10 is now the vector upper bound, not n-1. Let me re-think.
	# I need n-1 as the upper bound for i. Let me use a different approach.
	# Actually, let me just use rsi (n) directly.
	# i goes from 1 to n-2, so i < n-1
	# n-1 = rsi - 1
	cmpq %rsi, %r12
	# i < n means i <= n-1, but we want i <= n-2, so i < n-1
	# Let me compute n-1 once.
	# Actually, let me just do: i starts at 1, loop while i < n-1
	# n-1 = (n-2)+1. Let me just use a register for n-1.
	# This is getting messy. Let me restructure.

	# Let me just recompute the bounds properly.
	# I'll use r9 for n-2 (interior size)
	# and use that for bounds checking.

	# Actually, let me just redo the code more carefully.

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.Lzero_dot_two:
	.quad 0x3FBB333333333333

	.section .text
