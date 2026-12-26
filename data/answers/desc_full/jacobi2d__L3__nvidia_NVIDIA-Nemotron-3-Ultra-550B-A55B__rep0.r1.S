.section .rodata
.align 8
.LC0:
	.double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
	# Prologue: save callee-saved registers
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Save arguments in callee-saved registers
	mov	%rdi, %r15		# tsteps
	mov	%rsi, %r14		# n
	mov	%rdx, %r13		# A
	mov	%rcx, %r12		# B

	# Compute constants
	mov	%r14, %rbx
	shl	$3, %rbx			# %rbx = row_stride = n * 8

	# max_vec_offset = (n-5)*8
	mov	%r14, %r10
	sub	$5, %r10
	shl	$3, %r10			# %r10 = max_vec_offset

	# col_end_offset = (n-2)*8
	mov	%r14, %r11
	sub	$2, %r11
	shl	$3, %r11			# %r11 = col_end_offset

	# row_end_offset = (n-2)*row_stride (store on stack)
	mov	%r14, %rax
	sub	$2, %rax
	imul	%rbx, %rax
	push	%rax			# stack slot for row_end_offset (at 8(%rbp) after pushes? Actually we push after rbp, so it's at -8(%rbp) if we set rbp after pushes? Let's use stack relative to rbp.)
	# We'll keep row_end_offset at -8(%rbp) by adjusting after setting rbp.
	# But we already pushed 6 registers (rbp, rbx, r12, r13, r14, r15) = 48 bytes.
	# Then we push row_end_offset -> 56 bytes. Then we can subtract more if needed.
	# Instead, let's allocate space at the beginning.
	# We'll do: sub $8, %rsp after pushes, then store row_end_offset at (%rsp).
	# But we already pushed row_end_offset. Let's restructure prologue.

	# Actually, we can just keep row_end_offset in a register? We have no free callee-saved.
	# We'll use the stack slot we just pushed. It's at 0(%rsp) now. But we will push/pop more? No.
	# We'll access it as 0(%rsp) but after the sweep code we might push more? No.
	# Let's just use a fixed stack slot relative to %rbp.
	# We'll set up %rbp after all pushes, then store row_end_offset at -8(%rbp).
	# But we already pushed row_end_offset before setting %rbp? We set %rbp at the beginning.
	# Let's redo prologue cleanly.

	# We'll restart the function with a cleaner prologue.
	# But since we are in the middle, let's just adjust: we have pushed row_end_offset.
	# Now %rsp points to row_end_offset. We can keep it there and reference as (%rsp).
	# However, the sweep code uses the stack for nothing else. So we can use (%rsp) for row_end_offset.
	# But we also need to pass this to the sweep? We'll just load it when needed.

	# Load constant 0.2 into %ymm0
	vbroadcastsd .LC0(%rip), %ymm0

	# Initialize src and dst pointers
	mov	%r13, %r8			# src = A
	mov	%r12, %r9			# dst = B

	# Outer loop over tsteps
	test	%r15, %r15
	jz	.done

.tstep_loop:
	# ---- First sweep: src (%r8) -> dst (%r9) ----
	# Compute end_row_ptr = src + row_end_offset
	mov	(%rsp), %rax		# row_end_offset
	add	%r8, %rax
	mov	%rax, %rdx		# %rdx = end_row_ptr

	# Initialize row pointers for i=1
	mov	%r8, %r11		# src_row_im1 = src
	lea	(%r8,%rbx), %rsi	# src_row_i = src + row_stride
	lea	(%r8,%rbx,2), %rdi	# src_row_ip1 = src + 2*row_stride
	lea	(%r9,%rbx), %rcx	# dst_row_i = dst + row_stride

.row_loop1:
	cmp	%rdx, %rsi
	jg	.row_loop_end1

	# Vector loop
	mov	$8, %rax		# start offset = 8 (column 1)
	cmp	$8, %r10
	jl	.scalar_loop1		# skip vector loop if max_vec_offset < 8

.vec_loop1:
	vmovupd	(%r11,%rax), %ymm1	# up
	vmovupd	(%rdi,%rax), %ymm2	# down
	vmovupd	(%rsi,%rax), %ymm3	# center
	vmovupd	-8(%rsi,%rax), %ymm4	# left
	vmovupd	8(%rsi,%rax), %ymm5	# right

	vaddpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm5, %ymm3, %ymm3

	vmulpd	%ymm0, %ymm3, %ymm3

	vmovupd	%ymm3, (%rcx,%rax)

	add	$32, %rax
	cmp	%r10, %rax
	jle	.vec_loop1

.scalar_loop1:
	cmp	%r11, %rax
	jg	.scalar_loop_end1

.scalar_iter1:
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
	cmp	%r11, %rax
	jle	.scalar_iter1

.scalar_loop_end1:
	# Advance to next row
	add	%rbx, %r11
	add	%rbx, %rsi
	add	%rbx, %rdi
	add	%rbx, %rcx

	jmp	.row_loop1

.row_loop_end1:

	# Swap src and dst
	xchg	%r8, %r9

	# ---- Second sweep: src (%r8) -> dst (%r9) ----
	mov	(%rsp), %rax		# row_end_offset
	add	%r8, %rax
	mov	%rax, %rdx		# %rdx = end_row_ptr

	mov	%r8, %r11		# src_row_im1
	lea	(%r8,%rbx), %rsi	# src_row_i
	lea	(%r8,%rbx,2), %rdi	# src_row_ip1
	lea	(%r9,%rbx), %rcx	# dst_row_i

.row_loop2:
	cmp	%rdx, %rsi
	jg	.row_loop_end2

	mov	$8, %rax
	cmp	$8, %r10
	jl	.scalar_loop2

.vec_loop2:
	vmovupd	(%r11,%rax), %ymm1
	vmovupd	(%rdi,%rax), %ymm2
	vmovupd	(%rsi,%rax), %ymm3
	vmovupd	-8(%rsi,%rax), %ymm4
	vmovupd	8(%rsi,%rax), %ymm5

	vaddpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm5, %ymm3, %ymm3

	vmulpd	%ymm0, %ymm3, %ymm3

	vmovupd	%ymm3, (%rcx,%rax)

	add	$32, %rax
	cmp	%r10, %rax
	jle	.vec_loop2

.scalar_loop2:
	cmp	%r11, %rax
	jg	.scalar_loop_end2

.scalar_iter2:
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
	cmp	%r11, %rax
	jle	.scalar_iter2

.scalar_loop_end2:
	add	%rbx, %r11
	add	%rbx, %rsi
	add	%rbx, %rdi
	add	%rbx, %rcx

	jmp	.row_loop2

.row_loop_end2:

	# Swap back
	xchg	%r8, %r9

	dec	%r15
	jnz	.tstep_loop

.done:
	# Clean up stack: pop row_end_offset
	pop	%rax

	# Epilogue
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
