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
	pushq %r12  # placeholder to keep stack aligned? Actually we push 4 regs = 32 bytes, which is fine.
	# Wait, 4 pushes of 8 bytes = 32 bytes. Entry stack is 16-aligned, after 4 pushes it's still 16-aligned.

	# Save arguments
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
	leaq (, %rax, 8), %rax  # rax = (i*n) * 8

	# Row pointer in L
	leaq (%r13, %rax), %r9   # r9 = L + (i*n)*8

	# Length of current row segment = i + 1
	leaq 1(, %r8, 1), %rcx   # rcx = i + 1 (use rcx as temp, but we saved y in r15, so rcx is free)

	# Compute q = rcx >> 2, rem = rcx & 3
	movq %rcx, %rdx
	shrq $2, %rdx          # rdx = q
	movq %rcx, %r10
	andq $3, %r10          # r10 = rem

	# Initialize AVX accumulator ymm0 to zero
	vxorpd %ymm0, %ymm0

	# Process q full 4-element chunks
	# Pointers: L row starts at r9, x starts at r14
	movq %r9, %rsi         # rsi = pointer to current position in L row
	movq %r14, %rbx        # rbx = pointer to current position in x
	movq %rdx, %r11        # r11 = q (loop counter for AVX chunks)

.Lavx_loop:
	cmpq $0, %r11
	je .Lrem_start         # if q == 0, skip to remainder

	vmovupd (%rsi), %ymm1   # load 4 doubles from L
	vmovupd (%rbx), %ymm2   # load 4 doubles from x
	vfmulpd %ymm1, %ymm2, %ymm0  # ymm0 += ymm1 * ymm2 (element-wise)
	
	addq $32, %rsi          # advance L pointer by 32 bytes (4 doubles)
	addq $32, %rbx          # advance x pointer by 32 bytes
	decq %r11
	jmp .Lavx_loop

.Lrem_start:
	# Process remaining rem elements (0 to 3)
	# Current positions: rsi (L row), rbx (x), r10 = rem
	movq $0, %r11           # r11 = j (loop counter for remainder)

.Lrem_loop:
	cmpq %r10, %r11
	jge .Lhsum_start        # if j >= rem, done with remainder

	vmovsd (%rsi), %xmm1    # load one double from L
	vmovsd (%rbx), %xmm2    # load one double from x
	vmulsd %xmm1, %xmm2, %xmm3  # xmm3 = L[i][j] * x[j]
	vaddsd %xmm3, %xmm0, %xmm0  # add to accumulator (low 64 bits of xmm0)
	
	addq $8, %rsi           # advance L pointer by 8 bytes
	addq $8, %rbx           # advance x pointer by 8 bytes
	incq %r11
	jmp .Lrem_loop

.Lhsum_start:
	# Horizontal sum of ymm0 (4 doubles) + scalar in xmm0 (which is in the low 64 bits of ymm0)
	# Actually, the remainder was accumulated in xmm0 (lower 64 bits of ymm0).
	# The AVX chunks accumulated in ymm0 (all 4 lanes).
	# So ymm0[0] contains the sum of the remainder, and ymm0[1..3] contain partial sums from AVX.
	# We need to sum all 4 lanes.
	
	# Extract high 128 bits
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = ymm0[2..3]
	vaddpd %xmm0, %xmm1, %xmm1     # xmm1 = ymm0[0..1] + ymm0[2..3]
	
	# Now xmm1 has [sum0+sum2, sum1+sum3]
	vextractf128 $1, %ymm0, %xmm2   # This is wrong, we already used xmm1. Let me re-think.
	
	# Correct approach:
	# ymm0 = [a, b, c, d] where a includes the remainder sum
	# We want a+b+c+d
	# Step 1: xmm1 = ymm0[2..3] = [c, d]
	#          xmm0 = ymm0[0..1] = [a, b]
	# Step 2: xmm1 = [a+c, b+d] (add low and high)
	# Step 3: shuffle and add to get a single scalar
	
	# Let me redo this properly
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d] (high 128 bits)
	vaddpd %xmm0, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
	
	# Now we need to sum the two elements of xmm1
	# Use shufpd to swap, then add
	vshufpd $1, %xmm1, %xmm1, %xmm2  # xmm2 = [b+d, a+c] (swap lanes)
	vaddsd %xmm1, %xmm2, %xmm2      # xmm2 = (a+c) + (b+d) = a+b+c+d (in low 64 bits)
	
	# Store result to y[i]
	vmovsd %xmm2, 8(%r15, %r8, 8)  # y[i] = result
	
	# Increment i
	incq %r8
	jmp .Louter

.Ldone:
	# Epilogue
	popl %r12   # This pops the placeholder
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	ret

	.size trmv, .-trmv
	.section .note.GNU-stack, "", @progbits
