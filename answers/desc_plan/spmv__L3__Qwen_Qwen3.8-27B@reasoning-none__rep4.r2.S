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
	pushq %r10
	pushq %r11
	movq %rsp, %rbp

	# Map input arguments to saved registers
	# Arguments (System V ABI):
	# %rdi: nrows
	# %rsi: ncols (unused in computation, assumed valid)
	# %rdx: rowptr
	# %rcx: col
	# %r8:  val
	# %r9:  x
	# Stack (%rsp+0x10 initially, now deeper): y

	# Calculate offset for y
	# Initial RSP was R.
	# Pushed 8 registers = 64 bytes.
	# Current RSP = R - 64.
	# y is at R + 48 (6th argument).
	# Offset = (R + 48) - (R - 64) = 112.
	movq 112(%rsp), %rbx   # rbx = y

	movq %rdx, %r12        # r12 = rowptr
	movq %rcx, %r13        # r13 = col
	movq %r8,  %r14        # r14 = val
	movq %r9,  %r15        # r15 = x
	movq %rdi, %r11        # r11 = nrows

	movq $0, %rax          # rax = row index i (0 to nrows-1)

.row_loop:
	cmpq %r11, %rax
	jge .finish_outer

	# Load row pointers for current row i
	# start = rowptr[i]
	# end = rowptr[i+1]
	movq (%r12, %rax, 8), %r10   # r10 = start
	movq 8(%r12, %rax, 8), %r9   # r9 = end

	# Initialize scalar accumulator to 0.0
	vxorpd %xmm0, %xmm0, %xmm0

	# Check if row is empty
	cmpq %r10, %r9
	jg .store_row

	# Setup inner loop
	# rsi = current index j (starts at r10)
	movq %r10, %rsi

	# r8 is used for temp column index
	# r9 is end bound

.inner_loop:
	cmpq %r9, %rsi
	jge .store_row

	# 1. Load column index c = col[j]
	movq (%r13, %rsi, 8), %r8    # r8 = col[j]

	# 2. Load value v = val[j]
	movsd (%r14, %rsi, 8), %xmm1 # xmm1 = val[j]

	# 3. Load vector element x[c]
	movsd (%r15, %r8, 8), %xmm2  # xmm2 = x[c]

	# 4. Multiply v * x[c]
	mulpd %xmm2, %xmm1           # xmm1 = v * x[c]

	# 5. Add to accumulator
	addpd %xmm1, %xmm0           # xmm0 += v * x[c]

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
	leave
	ret

	.size spmv, .-spmv
