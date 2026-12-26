	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# Load arguments into callee-saved registers
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %rsp+8 (after push rbp) is the 6th arg y
	# Original %rsp was stack_ptr.
	# After push rbp, rsp = stack_ptr - 8.
	# The arguments are at:
	# [old_rsp + 0] = nrows
	# [old_rsp + 8] = ncols
	# [old_rsp + 16] = rowptr
	# [old_rsp + 24] = col
	# [old_rsp + 32] = val
	# [old_rsp + 40] = x
	# [old_rsp + 48] = y
	# Since we pushed 6 registers, new_rsp = old_rsp - 48.
	# So y is at (%rsp + 48) + 8 = (%rsp + 56)?
	# Wait.
	# Entry rsp = R.
	# Args:
	#   R+0: nrows
	#   R+8: ncols
	#   R+16: rowptr
	#   R+24: col
	#   R+32: val
	#   R+40: x
	#   R+48: y
	#
	# Prologue:
	# push rbp -> rsp = R-8
	# push rbx -> rsp = R-16
	# push r12 -> rsp = R-24
	# push r13 -> rsp = R-32
	# push r14 -> rsp = R-40
	# push r15 -> rsp = R-48
	#
	# So y is at R+48.
	# Current rsp is R-48.
	# R+48 - (R-48) = 96.
	# So y is at (%rsp + 96).
	# Let's verify.
	# movq 96(%rsp), %rbx  # y

	movq 96(%rsp), %rbx  # y

	movq %rdx, %r12      # rowptr
	movq %rcx, %r13      # col
	movq %r8, %r14       # val
	movq %r9, %r15       # x
	movq %rdi, %r11      # nrows

	movq $0, %rax        # row index i

.outer_loop:
	cmpq %r11, %rax
	jge .end

	# Load rowptr[i] and rowptr[i+1]
	movq (%r12, %rax, 8), %r10   # start = rowptr[i]
	movq 8(%r12, %rax, 8), %r9   # end = rowptr[i+1]

	# Initialize accumulator to 0
	vxorpd %ymm0, %ymm0, %ymm0

	cmpq %r9, %r10
	jg .store_row  # If end < start (shouldn't happen, but if equal, skip loop)

	movq %r10, %rsi  # current index j

	# Vector loop: process 4 elements at a time
	vect_loop_check:
	cmpq $4, %r9
	subq %rsi, %r9
	jb .scalar_remainder  # Not enough for 4 elements

	# Inside vector loop
	# rsi = j
	# r14 = val base
	# r13 = col base
	# r15 = x base

	vmovupd (%r14, %rsi, 8), %ymm1  # val[j..j+3]
	vmovupd (%r13, %rsi, 8), %ymm2  # col[j..j+3]
	vgatherqpd (%r15, %ymm2, 8), %ymm3  # x[col[j..j+3]]
	vmulpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0

	addq $4, %rsi
	subq $4, %r9
	jmp .vect_loop_check

.scalar_remainder:
	# r9 still holds remaining count? No, we modified r9.
	# Let's reload or recompute.
	# Actually, r9 was end. We did r9 = end - rsi. Then r9 -= 4.
	# So r9 is now (end - rsi) after subtracting 4? No.
	# Let's use a separate register for count or just compare rsi to end.
	# Let's reload end into r8 for comparison.
	movq 8(%r12, %rax, 8), %r8  # end

	# Scalar loop for remainder
	cmpq %r8, %rsi
	jge .horiz_sum

	# Process one element
	movq (%r13, %rsi, 8), %rdx    # col[j]
	movsd (%r14, %rsi, 8), %xmm1 # val[j]
	movsd (%r15, %rdx, 8), %xmm2 # x[col[j]]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0  # Add to low part of ymm0

	addq $1, %rsi
	cmpq %r8, %rsi
	jl .scalar_remainder

.horiz_sum:
	# ymm0 contains partial sums in 4 lanes.
	# Extract high 128 bits
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm0, %xmm1, %xmm0

	# Sum 4 doubles in xmm0
	# xmm0: [d3, d2, d1, d0]
	# Add d2+d3 and d0+d1? Or just pair them.
	movhlps %xmm0, %xmm1  # xmm1: [d3, d3, d1, d1] - wait
	# movhlps xmm1, xmm0: xmm1 gets high 64 of xmm0 (d3, d2)
	# Let's do:
	# xmm1 = high 64 bits of xmm0 (d3, d2)
	# xmm0 = low 64 bits of xmm0 (d1, d0)
	# Add xmm1 + xmm0 -> [d3+d1, d2+d0]
	# Then add the two halves.

	movhlps %xmm0, %xmm1
	addsd %xmm1, %xmm0  # Wait, addsd adds low double.
	# xmm0 low: d1, high: d2? No.
	# SSE2 layout:
	# xmm0: [d1 (high 32-63? No), d0 (low 64)]
	# Doubles are 64-bit.
	# xmm0 contains two doubles: [elem1, elem0] where elem0 is bits 0-63, elem1 is bits 64-127.
	# After vaddpd %xmm0, %xmm1, %xmm0:
	# xmm0: [d3+d1, d2+d0]
	# Let S1 = d3+d1, S2 = d2+d0.
	# We need S1 + S2.
	# movhlps xmm1, xmm0: xmm1 gets high double (S1).
	# addsd xmm1, xmm0: xmm0 low double becomes S2 + S1.
	movhlps %xmm0, %xmm1
	addsd %xmm1, %xmm0

	# Store to y[i]
	movsd %xmm0, (%rbx, %rax, 8)

.add_row:
	addq $1, %rax
	jmp .outer_loop

.end:
	# Epilogue
	leave
	ret

	.size spmv, .-spmv
