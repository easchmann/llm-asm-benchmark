.section .rodata
.align 8
.LC0:
	.double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

.macro SWEEP
	# %r8 = src_base, %r9 = dst_base
	# %rbx = row_stride
	# %r12 = n
	# %ymm0 = 0.2
	# Stack frame (rbp-based):
	#   -8(%rbp)  = n_minus_2 (unused in sweep)
	#   -16(%rbp) = col_end_offset = (n-2)*8
	#   -24(%rbp) = max_vec_offset = (n-5)*8  (later reused for saved_end_row_ptr)
	#   -32(%rbp) = row_end_offset = (n-2)*row_stride

	# Compute end_row_ptr = src_base + row_end_offset
	mov	-32(%rbp), %rax
	add	%r8, %rax
	mov	%rax, %rdx			# %rdx = end_row_ptr

	# Load max_vec_offset into %r10
	mov	-24(%rbp), %r10		# %r10 = max_vec_offset

	# Initialize row pointers for i=1
	mov	%r8, %r11			# src_row_im1 = src_base
	lea	(%r8,%rbx), %rsi		# src_row_i = src_base + row_stride
	lea	(%r8,%rbx,2), %rdi		# src_row_ip1 = src_base + 2*row_stride
	lea	(%r9,%rbx), %rcx		# dst_row_i = dst_base + row_stride

.row_loop\@:
	cmp	%rdx, %rsi
	jg	.row_loop_end\@

	# Vector loop setup
	mov	$8, %rax			# start offset = 8 (column 1)
	cmp	$8, %r10
	jl	.scalar_loop\@		# skip vector loop if max_vec_offset < 8

.vec_loop\@:
	vmovupd	(%r11,%rax), %ymm1		# up
	vmovupd	(%rdi,%rax), %ymm2		# down
	vmovupd	(%rsi,%rax), %ymm3		# center
	vmovupd	-8(%rsi,%rax), %ymm4		# left
	vmovupd	8(%rsi,%rax), %ymm5		# right

	vaddpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm5, %ymm3, %ymm3

	vmulpd	%ymm0, %ymm3, %ymm3

	vmovupd	%ymm3, (%rcx,%rax)

	add	$32, %rax
	cmp	%r10, %rax
	jle	.vec_loop\@

.scalar_loop\@:
	# Save end_row_ptr (reuse -24(%rbp) since max_vec_offset is in %r10)
	mov	%rdx, -24(%rbp)
	# Load col_end_offset
	mov	-16(%rbp), %rdx		# %rdx = col_end_offset

	cmp	%rdx, %rax
	jg	.scalar_loop_end\@

.scalar_iter\@:
	vmovsd	(%rsi,%rax), %xmm3
	vmovsd	-8(%rsi,%rax), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	8(%rsi,%rax), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	(%r11,%rax), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	(%rdi,%rax), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax)

	add	$8, %rax
	cmp	%rdx, %rax
	jle	.scalar_iter\@

.scalar_loop_end\@:
	# Restore end_row_ptr
	mov	-24(%rbp), %rdx

	# Advance to next row
	add	%rbx, %r11
	add	%rbx, %rsi
	add	%rbx, %rdi
	add	%rbx, %rcx

	jmp	.row_loop\@

.row_loop_end\@:
.endm

jacobi2d:
	# Prologue
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$32, %rsp			# locals: -8, -16, -24, -32

	# Save arguments
	mov	%rdi, %r15			# tsteps
	mov	%rsi, %r12			# n
	mov	%rdx, %r13			# A
	mov	%rcx, %r14			# B

	# Compute constants
	mov	%r12, %rbx
	shl	$3, %rbx			# %rbx = row_stride = n*8

	mov	%r12, %rax
	sub	$5, %rax
	shl	$3, %rax
	mov	%rax, -24(%rbp)		# max_vec_offset = (n-5)*8

	mov	%r12, %rax
	sub	$2, %rax
	imul	%rbx, %rax
	mov	%rax, -32(%rbp)		# row_end_offset = (n-2)*row_stride

	mov	%r12, %rax
	sub	$2, %rax
	mov	%rax, -8(%rbp)		# n_minus_2 (unused)
	shl	$3, %rax
	mov	%rax, -16(%rbp)		# col_end_offset = (n-2)*8

	# Load constant 0.2
	vbroadcastsd .LC0(%rip), %ymm0

	# Initialize current src/dst
	mov	%r13, %r8			# src = A
	mov	%r14, %r9			# dst = B

	# Outer loop over tsteps
	test	%r15, %r15
	jz	.done

.tstep_loop:
	# First sweep: src -> dst
	SWEEP

	# Swap src and dst
	xchg	%r8, %r9

	# Second sweep: src -> dst
	SWEEP

	# Swap back
	xchg	%r8, %r9

	dec	%r15
	jnz	.tstep_loop

.done:
	# Epilogue
	add	$32, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
