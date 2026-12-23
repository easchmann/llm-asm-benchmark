	.text
	.globl spmv
	.type spmv, @function
spmv:
	# System V calling convention:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# y   = seventh argument, on stack at 8(%rsp) on entry

	# Save callee-saved registers we will use
	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	# Adjust stack pointer to point to y (7th arg)
	# On entry: [rsp]=return address, [rsp+8]=y
	# After 5 pushes: [rsp]=r15, [rsp+8]=r14, [rsp+16]=r13, [rsp+24]=r12, [rsp+32]=rbx, [rsp+40]=return addr, [rsp+48]=y
	# But it's easier to load y before pushing or compute it carefully.
	# Let's reload y from the original stack position.
	# The original rsp is now rsp + 5*8 = rsp + 40
	# So y is at (original_rsp + 8) = (%rsp + 48)

	movq   40(%rsp), %r14       # r14 = y (7th arg)

	# Save arguments
	movq   %rdi, %rbx           # rbx = nrows
	movq   %rsi, %r12           # r12 = ncols (not really needed except for bounds, but we trust indices)
	movq   %rdx, %r13           # r13 = rowptr
	movq   %rcx, %r15           # r15 = col

	# r8 = val, r9 = x are still in their argument registers

.Lrow_loop:
	testq  %rbx, %rbx
	jle    .Ldone

	# Load rowptr[i] and rowptr[i+1]
	movq   (%r13), %rax         # rax = k = rowptr[i]
	movq   8(%r13), %rsi        # rsi = end = rowptr[i+1]

	# Initialize sum to 0.0
	pxor   %xmm0, %xmm0         # xmm0 = 0.0

.Linner:
	cmpq   %rsi, %rax
	jge    .Linner_done

	# c = col[k]
	# col is an array of long, so col[k] is at col + 8*k
	movq   (%r15,%rax,8), %r11  # r11 = col[k]

	# val[k] is at val + 8*k
	movsd  (%r8,%rax,8), %xmm1  # xmm1 = val[k]

	# x[c] is at x + 8*c
	movsd  (%r9,%r11,8), %xmm2  # xmm2 = x[c]

	mulsd  %xmm2, %xmm1         # xmm1 = val[k] * x[c]
	addsd  %xmm1, %xmm0         # xmm0 += xmm1

	incq   %rax
	jmp    .Linner

.Linner_done:
	movsd  %xmm0, (%r14)        # y[i] = sum

	# Advance pointers
	addq   $8, %r13             # rowptr pointer moves to next (i -> i+1)
	addq   $8, %r14             # y pointer moves to next
	decq   %rbx
	jmp    .Lrow_loop

.Ldone:
	# Restore callee-saved registers
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbx
	ret

	.size spmv, .-spmv
	.section .note.GNU-stack,"",%progbits
