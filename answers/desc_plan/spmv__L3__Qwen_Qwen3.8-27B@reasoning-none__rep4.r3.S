	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Prologue: save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up stack frame
	# RSP before push rbp: R
	# After all pushes (6 regs): R - 6*8 = R - 48
	# y is 6th arg, at R + 48
	# Current RSP = R - 48
	# Offset = (R + 48) - (R - 48) = 96
	movq %rsp, %rbp

	# Map input arguments to saved registers
	# %rdi: nrows
	# %rsi: ncols
	# %rdx: rowptr
	# %rcx: col
	# %r8:  val
	# %r9:  x
	# Stack: y

	movq %rdx, %r12        # r12 = rowptr
	movq %rcx, %r13        # r13 = col
	movq %r8,  %r14        # r14 = val
	movq %r9,  %r15        # r15 = x
	movq 96(%rsp), %rbx    # rbx = y
	movq %rdi, %r11        # r11 = nrows (using r11 as temp since it's not in our save list, but wait, r11 is not callee-saved. We need to be careful. Let's use r12-r15 and rbx. r11 is fine to use freely as it's volatile.)

	# Actually, r11 is volatile, so we can use it.
	# Let's re-verify the stack offset.
	# Initial RSP = R
	# push rbp -> RSP = R-8
	# push rbx -> RSP = R-16
	# push r12 -> RSP = R-24
	# push r13 -> RSP = R-32
	# push r14 -> RSP = R-40
	# push r15 -> RSP = R-48
	# mov rsp, rbp
	# y is at R + 48.
	# Current RSP = R - 48.
	# Address of y = RSP + 96. Correct.

	movq $0, %rax          # rax = row index i

.row_loop:
	cmpq %r11, %rax
	jge .finish_outer

	# Load row pointers for current row i
	# start = rowptr[i]
	# end = rowptr[i+1]
	movq (%r12, %rax, 8), %rdx   # rdx = start
	movq 8(%r12, %rax, 8), %rcx  # rcx = end

	# Initialize scalar accumulator to 0.0
	vxorpd %xmm0, %xmm0, %xmm0

	# Check if row is empty
	cmpq %rdx, %rcx
	jge .store_row   # if start >= end, row is empty

	# Setup inner loop
	# rsi = current index j (starts at rdx)
	movq %rdx, %rsi

.inner_loop:
	cmpq %rcx, %rsi
	jge .store_row

	# 1. Load column index c = col[j]
	movq (%r13, %rsi, 8), %r8    # r8 = col[j]

	# 2. Load value v = val[j]
	movsd (%r14, %rsi, 8), %xmm1 # xmm1 = val[j]

	# 3. Load vector element x[c]
	movsd (%r15, %r8, 8), %xmm2  # xmm2 = x[c]

	# 4. Multiply v * x[c]
	vmulpd %xmm2, %xmm1, %xmm1   # xmm1 = v * x[c]

	# 5. Add to accumulator
	vaddpd %xmm1, %xmm0, %xmm0   # xmm0 += v * x[c]

	# 6. Increment j
	addq $1, %rsi
	jmp .inner_loop

.store_row:
	# Store result y[i] = xmm0
	movsd %xmm0, (%rbx, %rax, 8)

	# Next row
	addq $1, %rax
	jmp .row_loop

.finish_outer:
	# Epilogue: restore registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size spmv, .-spmv
