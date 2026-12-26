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
	# y   = seventh argument, on stack at 8(%rsp)

	movq  8(%rsp), %r10         # r10 = y (output pointer)
	movq  %rdi, %rbx            # rbx = nrows (row counter)

.Lrow_loop:
	testq %rbx, %rbx
	jle   .Ldone

	# Load rowptr[i] and rowptr[i+1]
	movq  (%rdx), %rax          # rax = k = rowptr[i]
	movq  8(%rdx), %rsi         # rsi = end = rowptr[i+1]
	# rsi is ncols in the calling convention, but we no longer need it.
	# We'll use rsi as the end index.

	# Initialize sum to 0.0
	pxor  %xmm0, %xmm0          # xmm0 = 0.0 (lower 64 bits), upper bits also zeroed by pxor

.Linner:
	cmpq  %rsi, %rax
	jge   .Linner_done

	# c = col[k]
	movq  (%rcx,%rax,8), %r11   # r11 = col[k]
	# val[k]
	movsd (%r8,%rax,8), %xmm1   # xmm1 = val[k]
	# x[c]
	movsd (%r9,%r11,8), %xmm2   # xmm2 = x[c]
	mulsd %xmm2, %xmm1          # xmm1 = val[k] * x[c]
	addsd %xmm1, %xmm0          # xmm0 += xmm1

	incq  %rax
	jmp   .Linner

.Linner_done:
	movsd %xmm0, (%r10)         # y[i] = sum

	# Advance
	addq  $8, %rdx              # rowptr pointer moves to next
	addq  $8, %r10              # y pointer moves to next
	decq  %rbx
	jmp   .Lrow_loop

.Ldone:
	ret

	.size spmv, .-spmv
	.section .note.GNU-stack,"",%progbits
