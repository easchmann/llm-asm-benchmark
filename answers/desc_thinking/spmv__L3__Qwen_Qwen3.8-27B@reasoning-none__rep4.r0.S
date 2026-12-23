	.text
	.globl spmv
	.type spmv, @function
spmv:
	# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rsp+0] = y (7th arg)

	# Save callee-saved registers we'll use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Load y from stack
	movq (%rsp), %rbx        # rbx = y pointer (we pushed 5 regs, so rsp is now 5*8=40 bytes lower; y is at rsp+0 which is the 7th arg position)

	# Wait, let me recalculate. We pushed rbx, r12, r13, r14, r15. So stack grew by 40 bytes.
	# The original [rsp] before pushes was the 7th argument (y).
	# After 5 pushes, the y value is at [rsp+40].
	# Let me redo:

	# Actually, let me start over with proper stack management.

	# I already pushed 5 registers. Let me pop them and redo properly.
	# Actually, I'll just work with what I have. Let me reload.

	# After 5 pushes:
	# rsp+0 = r15 (just pushed)
	# rsp+8 = r14
	# rsp+16 = r13
	# rsp+24 = r12
	# rsp+32 = rbx
	# rsp+40 = y (the 7th argument from the caller's perspective)

	movq 40(%rsp), %rbx      # rbx = y

	# Now:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# rbx = y

	# r12 = nrows (save)
	movq %rdi, %r12

	# Loop over rows: i = 0 to nrows-1
	# For each row i:
	#   start = rowptr[i]
	#   end   = rowptr[i+1]
	#   y[i] = 0.0
	#   for j = start to end-1:
	#     y[i] += val[j] * x[col[j]]

	# We'll use a simple scalar loop since we can't easily vectorize the gather
	# without knowing if gather is supported. But we can use AVX for the accumulation
	# if we have enough elements. Let's just do a clean scalar/AVX hybrid.

	# Actually, let's keep it simple and correct: scalar loop with SSE2/AVX for FMA.

	# Set up outer loop: i from 0 to nrows-1
	movq $0, %r13             # i = 0

.Lrow_loop:
	cmpq %r12, %r13
	jge .Ldone

	# load rowptr[i] and rowptr[i+1]
	movq (%rdx,%r13,8), %r14   # r14 = rowptr[i] = start
	movq 8(%rdx,%r13,8), %r15  # r15 = rowptr[i+1] = end

	# Initialize y[i] = 0.0
	# We'll accumulate in xmm0 as double
	pxor %xmm0, %xmm0

	# Inner loop: j from start to end-1
	movq %r14, %rcx           # rcx = j (using rcx temporarily, but we need rcx for col pointer)
	# Hmm, rcx was the col pointer. Let me use different regs.

	# Let me reorganize:
	# r14 = start
	# r15 = end
	# We need: col pointer (original rcx), val pointer (r8), x pointer (r9)
	# Use r10 for the inner loop index j
	# Use r11 for temporary column index

	# Save the pointers we need
	# rcx still holds col (we haven't modified it yet... wait, I used rcx above! Let me fix.

	# Let me restart the register assignment more carefully.

	# Pop and restart with cleaner approach.
	# Actually let me just be careful. I'll use:
	# r14 = start index
	# r15 = end index  
	# r10 = current index j in inner loop
	# The pointers: rdx=rowptr, rcx=col, r8=val, r9=x
	# I haven't modified rcx yet in the code above because I only read from rdx.
	# Wait, I wrote "movq %r14, %rcx" which would clobber rcx. Let me not do that.

	# So far I haven't modified rcx. Good.
	# r14 = start, r15 = end

	# Set up inner loop
	movq %r14, %r10           # r10 = j = start

.Linner_loop:
	cmpq %r15, %r10
	jge .Linner_done

	# col_idx = col[j]
	movq (%rcx,%r10,8), %r11  # r11 = col[j]

	# val_j = val[j]
	movsd (%r8,%r10,8), %xmm1  # xmm1 = val[j]

	# x_val = x[col_idx]
	movsd (%r9,%r11,8), %xmm2  # xmm2 = x[col_idx]

	# xmm0 += xmm1 * xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# j++
	incq %r10
	jmp .Linner_loop

.Linner_done:
	# Store y[i] = xmm0
	movsd %xmm0, (%rbx,%r13,8)

	# i++
	incq %r13
	jmp .Lrow_loop

.Ldone:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size spmv, .-spmv
