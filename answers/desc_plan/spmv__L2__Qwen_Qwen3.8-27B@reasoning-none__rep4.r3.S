	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	# Arguments (System V ABI, x86-64):
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# [rsp+8] = y (7th argument, on the stack)

	# Save callee-saved registers
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Load y pointer from the stack.
	# At function entry, the 7th argument is at [rsp+8].
	# After `push %rbp` and the 5 register pushes, the stack layout has changed.
	# Let's re-calculate.
	# Entry: [rsp+8] = y
	# push %rbp: [rsp+0] = old rbp, y is now at [rsp+16]
	# push %rbx: [rsp+0] = rbx, y at [rsp+24]
	# push %r12: y at [rsp+32]
	# push %r13: y at [rsp+40]
	# push %r14: y at [rsp+48]
	# push %r15: y at [rsp+56]
	# So, load y from [rsp+56]
	mov	%r10, %r10  # noop to ensure r10 is volatile scratch
	mov	56(%rsp), %r10

	# %rbx = i (row index), initialize to 0
	mov	$0, %rbx
	# %rdi = nrows
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %r10 = y

	# Outer loop: for (i = 0; i < nrows; i++)
.Louter_loop:
	cmp	%rdi, %rbx
	jae	.Ldone

	# start = rowptr[i]
	mov	(%rdx, %rbx, 8), %r12
	# end = rowptr[i+1]
	# rowptr[i+1] is at address (rdx + (i+1)*8)
	lea	1(%rdx, %rbx, 8), %r14
	mov	(%r14), %r13

	# If start == end, y[i] = 0.0
	cmp	%r12, %r13
	je	.Lempty_row

	# Otherwise, compute y[i] = sum_{k=start}^{end-1} val[k] * x[col[k]]
	# Initialize accumulator to 0.0
	pxor	%xmm0, %xmm0

	# %rax = k (inner loop index)
	mov	%r12, %rax

.Linner_loop:
	cmp	%r13, %rax
	jae	.Linner_done

	# c = col[k]  (col is long array, 8-byte stride)
	mov	(%rcx, %rax, 8), %r11

	# v = val[k]  (val is double array, 8-byte stride)
	movsd	(%r8, %rax, 8), %xmm2

	# x_c = x[c]  (x is double array, 8-byte stride)
	movsd	(%r9, %r11, 8), %xmm1

	# product = v * x_c
	mulsd	%xmm1, %xmm2

	# sum += product
	addsd	%xmm2, %xmm0

	# k++
	inc	%rax
	jmp	.Linner_loop

.Linner_done:
	# y[i] = sum
	movsd	%xmm0, (%r10, %rbx, 8)
	jmp	.Lnext_row

.Lempty_row:
	# y[i] = 0.0
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%r10, %rbx, 8)

.Lnext_row:
	# i++
	inc	%rbx
	jmp	.Louter_loop

.Ldone:
	# Epilogue: restore callee-saved registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	spmv, .-spmv
	.section .note.GNU-stack,"",@progbits
