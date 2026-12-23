	.text
	.globl spmv
	.type spmv, @function

spmv:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	movq	%rsp, %rbp

	# Load y from stack: 7th argument is at [rbp+8+32] = [rbp+40]
	# Because we pushed 4 registers (32 bytes) and the 7th arg is at [old_rsp+8]
	# old_rsp = rbp + 32 (since rbp = rsp after pushes)
	# So y is at [rbp + 32 + 8] = [rbp + 40]
	movq	40(%rbp), %r10

	# %rdi = nrows
	# %rsi = ncols (not used, assuming valid CSR)
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# %r10 = y

	movq	$0, %rax          # rax = row index i

.spmv_outer:
	cmpq	%rdi, %rax
	jge	.Lspmv_done

	# Load rowptr[i] and rowptr[i+1]
	movq	(%rdx, %rax, 8), %r13   # r13 = rowptr[i]
	movq	8(%rdx, %rax, 8), %r14   # r14 = rowptr[i+1]

	# Initialize accumulator to 0.0
	movsd	$0.0, %xmm0   # Actually, use xorpd or movsd with zero. Let's use xorpd for speed if we clear both halves, but we only need lower double.
	# Better: movsd with zero constant or just set lower qword to 0.
	# In x86-64, movsd from memory or immediate isn't direct. Let's use a zero constant or xor.
	# Easiest: movq $0, %xmm0 (zeroes entire xmm register)
	movq	$0, %xmm0

	movq	%r13, %r12      # r12 = j (inner loop counter)

.spmv_inner:
	cmpq	%r14, %r12
	jge	.Lspmv_store_y

	# Load col[j]
	movq	(%rcx, %r12, 8), %r11   # r11 = col[j] (column index)

	# Load x[col[j]]
	movsd	(%r9, %r11, 8), %xmm1  # xmm1 = x[col[j]]

	# Load val[j]
	movsd	(%r8, %r12, 8), %xmm2  # xmm2 = val[j]

	# Multiply
	mulsd	%xmm1, %xmm2           # xmm2 = val[j] * x[col[j]]

	# Accumulate
	addsd	%xmm2, %xmm0           # xmm0 += val[j] * x[col[j]]

	incq	%r12
	jmp	.spmv_inner

.Lspmv_store_y:
	# Store y[i] = accumulator
	movsd	%xmm0, (%r10, %rax, 8)

	incq	%rax
	jmp	.spmv_outer

.Lspmv_done:
	# Epilogue
	leave
	ret

	.size spmv, .-spmv
