	.text
	.globl spmv
	.type spmv, @function

spmv:
	# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, y = [rsp+40]
	# Save rbp and r12, use only caller-saved registers except r12 for y.

	pushq %rbp
	movq %rsp, %rbp
	pushq %r12
	movq 40(%rsp), %r12    # r12 = y

	# rdi = nrows (loop counter for rows)
	# rdx = rowptr, we advance by 8 each row
	# r12 = y, we advance by 8 each row

.Lrow_loop:
	testq %rdi, %rdi
	jle .Ldone

	# Load rowptr[i] into rax (k), and rowptr[i+1] into rsi (end)
	movq (%rdx), %rax       # k = rowptr[i]
	movq 8(%rdx), %rsi      # end = rowptr[i+1]

	# Initialize sum to 0.0
	pxor %xmm0, %xmm0

	# rax = k, rsi = end
	# Loop over nonzeros
.Linner_loop:
	cmpq %rsi, %rax
	je .Linner_done

	# Load col[k]: col is in rcx, index is rax
	movq (%rcx, %rax, 8), %r11   # r11 = col[k]

	# Load val[k]: val is in r8
	movsd (%r8, %rax, 8), %xmm1  # xmm1 = val[k]

	# Load x[col[k]]: x is in r9, index is r11
	movsd (%r9, %r11, 8), %xmm2  # xmm2 = x[col[k]]

	# sum += val[k] * x[col[k]]
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0

	# k++
	addq $1, %rax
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
	addq $8, %rsp
	popq %rbp
	ret

	.size spmv, .-spmv
