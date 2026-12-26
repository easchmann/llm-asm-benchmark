	.text
	.globl trmv
	.type trmv, @function

	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
	# Prologue: save callee-saved registers
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments to callee-saved registers
	movq %rdi, %r12   # r12 = n
	movq %rsi, %r13   # r13 = L
	movq %rdx, %r14   # r14 = x
	movq %rcx, %r15   # r15 = y

	# Outer loop: for i = 0 to n-1
	movq $0, %r8       # r8 = i

.Louter:
	cmpq %r12, %r8
	je .Ldone          # if i == n, done

	# Compute row offset in L: (i * n) * 8 bytes
	movq %r8, %rax
	imulq %r12, %rax   # rax = i * n
	shlq $3, %rax      # rax = (i*n) * 8

	# Row pointer in L
	leaq (%r13, %rax), %r9   # r9 = L + (i*n)*8

	# Length of current row segment = i + 1
	leaq 1(, %r8, 1), %rcx   # rcx = i + 1

	# Compute q = rcx >> 2, rem = rcx & 3
	movq %rcx, %rdx
	shrq $2, %rdx          # rdx = q
	movq %rcx, %r10
	andq $3, %r10          # r10 = rem

	# Initialize AVX accumulator ymm0 to zero
	vxorpd %ymm0, %ymm0, %ymm0

	# Process q full 4-element chunks
	# Pointers: L row starts at r9, x starts at r14
	movq %r9, %rsi         # rsi = pointer to current position in L row
	movq %r14, %r11        # r11 = pointer to current position in x
	movq %rdx, %r10        # Wait, r10 is rem. Let me reassign.
	
	# Let me reassign registers:
	# rsi = current L pointer
	# r11 = current x pointer (r11 is caller-saved, we'll use it)
	# r10 = rem
	# rdx = q (loop counter)
	
	movq %r9, %rsi         # rsi = pointer to current position in L row
	movq %r14, %r11        # r11 = pointer to current position in x
	movq %rdx, %r10        # No, r10 should be rem. Let me fix this.
	
	# Let me redo the register assignment properly:
	# r8 = i (outer loop index)
	# r9 = row pointer in L (base for current row)
	# rcx = length (i+1)
	# rdx = q = length / 4
	# r10 = rem = length % 3
	# rsi = current pointer in L row (for inner loop)
	# r11 = current pointer in x (for inner loop)
	# r11 is caller-saved, so we can use it freely
	
	movq %r9, %rsi         # rsi = pointer to current position in L row
	movq %r14, %r11        # r11 = pointer to current position in x

.Lavx_loop:
	cmpq $0, %rdx
	je .Lrem_start         # if q == 0, skip to remainder

	vmovupd (%rsi), %ymm1   # load 4 doubles from L
	vmovupd (%r11), %ymm2   # load 4 doubles from x
	vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2 (element-wise)
	
	addq $32, %rsi          # advance L pointer by 32 bytes (4 doubles)
	addq $32, %r11          # advance x pointer by 32 bytes
	decq %rdx
	jmp .Lavx_loop

.Lrem_start:
	# Process remaining rem elements (0 to 3)
	# Current positions: rsi (L row), r11 (x), r10 = rem
	# We'll use scalar operations for the remainder, accumulating in a separate register
	# to avoid interfering with ymm0's lanes.
	
	# Initialize scalar accumulator (we'll use xmm3 as a scalar accumulator for the remainder)
	vxorpd %xmm3, %xmm3, %xmm3  # xmm3 = 0.0

	movq $0, %rdx           # rdx = j (loop counter for remainder)

.Lrem_loop:
	cmpq %r10, %rdx
	jge .Lhsum_start        # if j >= rem, done with remainder

	vmovsd (%rsi), %xmm1    # load one double from L
	vmovsd (%r11), %xmm2    # load one double from x
	vmulsd %xmm1, %xmm2, %xmm4  # xmm4 = L[i][j] * x[j]
	vaddsd %xmm4, %xmm3, %xmm3  # xmm3 += xmm4
	
	addq $8, %rsi           # advance L pointer by 8 bytes
	addq $8, %r11           # advance x pointer by 8 bytes
	incq %rdx
	jmp .Lrem_loop

.Lhsum_start:
	# Horizontal sum of ymm0 (4 doubles) + scalar remainder in xmm3
	# ymm0 = [a, b, c, d]
	# We want a+b+c+d, then add the remainder sum from xmm3
	
	# Extract high 128 bits
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d] (high 128 bits)
	vaddpd %xmm0, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
	
	# Now we need to sum the two elements of xmm1
	# Use shufpd to swap, then add
	vshufpd $1, %xmm1, %xmm1, %xmm2  # xmm2 = [b+d, a+c] (swap lanes)
	vaddsd %xmm1, %xmm2, %xmm2      # xmm2 = (a+c) + (b+d) = a+b+c+d (in low 64 bits)
	
	# Add the remainder sum from xmm3
	vaddsd %xmm3, %xmm2, %xmm2      # xmm2 = a+b+c+d + remainder_sum
	
	# Store result to y[i]
	vmovsd %xmm2, 0(%r15, %r8, 8)  # y[i] = result
	
	# Increment i
	incq %r8
	jmp .Louter

.Ldone:
	# Epilogue
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack, "", @progbits
