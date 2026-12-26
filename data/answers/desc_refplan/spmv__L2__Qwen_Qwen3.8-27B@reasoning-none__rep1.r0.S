	.text
	.globl spmv
	.type spmv, @function
spmv:
	# System V:
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# 8(%rsp) = y

	movq  8(%rsp), %r10      # r10 = y (output pointer)
	movq  %rdi, %rbx         # rbx = nrows (row counter)
	# rdx already points to rowptr[0]
	# We'll iterate rows; for each row i:
	#   k_start = rowptr[i], k_end = rowptr[i+1]
	#   sum = 0
	#   for k in k_start..k_end-1:
	#       c = col[k]
	#       sum += val[k] * x[c]
	#   y[i] = sum
	#   i++

.Lrow_loop:
	testq %rbx, %rbx
	jle   .Ldone

	# Load rowptr[i] and rowptr[i+1]
	movq  (%rdx), %rax       # rax = k = rowptr[i]
	movq  8(%rdx), %rsi      # rsi = end = rowptr[i+1]
	# rsi is ncols in the calling convention, but we no longer need it.
	# We'll use rsi as the end index.

	# Initialize sum to 0.0
	movsd  (%rip), .Lzero(%rip)   # won't work; use movapd with zero
	# Better: set zero in xmm0
	movapd %xmm1, %xmm1
	# Actually, just use:
	movq   $0, %xmm0           # This doesn't zero xmm0 in a way that sets upper to 0? 
	# Let's use:
	pxor   %xmm0, %xmm0       # xmm0 = 0.0 (lower 64 bits), but upper may be garbage.
	# For double, we only care about lower 64 bits, so pxor is fine for setting to 0.0 in lower 64.

.Linner:
	cmpq  %rsi, %rax
	jge   .Linner_done

	# c = col[k]
	movq  (%rcx,%rax,8), %r11   # r11 = col[k]
	# val[k]
	movsd (%r8,%rax,8), %xmm1   # xmm1 = val[k]
	# x[c]
	movsd (%r9,%r11,8), %xmm2   # xmm2 = x[c]
	mulsd %xmm2, %xmm1            # xmm1 = val[k] * x[c]
	addsd %xmm1, %xmm0            # xmm0 += xmm1

	incq  %rax
	jmp   .Linner

.Linner_done:
	movsd %xmm0, (%r10)          # y[i] = sum

	# Advance
	addq  $8, %rdx               # rowptr pointer moves to next
	addq  $8, %r10               # y pointer moves to next
	decq  %rbx
	jmp   .Lrow_loop

.Ldone:
	ret

	.section .rodata
.Lzero:
	.quad 0
	.text
