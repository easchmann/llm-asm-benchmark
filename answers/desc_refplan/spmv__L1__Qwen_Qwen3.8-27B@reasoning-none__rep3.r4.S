	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Arguments (System V x86-64):
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# y is the 7th argument, on the stack at 8(%rsp)

	# Save rbp and r12 (callee-saved)
	pushq %rbp
	movq %rsp, %rbp
	pushq %r12

	# After two pushes, %rsp has been decreased by 16.
	# Original %rsp (at function entry) is now at 16(%rsp).
	# The 7th argument y was at 8(%rsp) on entry, so now it's at 24(%rsp).
	movq 24(%rsp), %r12  # r12 = y

	# rdi = nrows (loop counter)
	# rdx = rowptr (advance by 8 each row)
	# r12 = y (advance by 8 each row)
	# rcx = col
	# r8 = val
	# r9 = x

.Lrow_loop:
	testq %rdi, %rdi
	jle .Ldone

	# Load rowptr[i] into rax (k), and rowptr[i+1] into r10 (end)
	movq (%rdx), %rax       # k = rowptr[i]
	movq 8(%rdx), %r10      # end = rowptr[i+1]

	# Initialize sum to 0.0
	pxor %xmm0, %xmm0

	# rax = k, r10 = end
	# Loop over nonzeros in this row
.Linner_loop:
	cmpq %r10, %rax
	je .Linner_done

	# Load col[k]: col is in rcx, index is rax
	# col is a long array, so each element is 8 bytes
	movq (%rcx, %rax, 8), %r11   # r11 = col[k]

	# Load val[k]: val is in r8, index is rax
	# val is a double array, so each element is 8 bytes
	movsd (%r8, %rax, 8), %xmm1  # xmm1 = val[k]

	# Load x[col[k]]: x is in r9, index is r11
	# x is a double array, so each element is 8 bytes
	movsd (%r9, %r11, 8), %xmm2  # xmm2 = x[col[k]]

	# sum += val[k] * x[col[k]]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# k++
	incq %rax
	jmp .Linner_loop

.Linner_done:
	# Store sum to y[i]
	movsd %xmm0, (%r12)

	# Advance pointers
	addq $8, %rdx       # rowptr += 1 element
	addq $8, %r12       # y += 1 element
	decq %rdi           # nrows--

	jmp .Lrow_loop

.Ldone:
	# Restore rbp and r12
	popq %r12
	popq %rbp
	ret

	.size spmv, .-spmv
