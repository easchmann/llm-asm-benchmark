# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Function: void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

	.text
	.globl atax
	.type atax, @function
	.p2align 4

atax:
	# Prologue
	pushq %rbp
	pushq %r15
	pushq %r14
	pushq %r13
	pushq %r12
	pushq %rbx
	pushq %r11
	subq $8, %rsp            # Ensure 16-byte alignment (6 pushes + 8 = 56 bytes from original rsp, which was 16-byte aligned)

	# Save arguments (System V AMD64 ABI)
	movq %rdi, %r12		# r12 = m
	movq %rsi, %rbx		# rbx = n
	movq %rdx, %r13		# r13 = A base
	movq %rcx, %r14		# r14 = x base
	movq %r8,  %r15		# r15 = y base
	movq %r9,  %rbp		# rbp = tmp base

	vxorps %ymm0, %ymm0, %ymm0	# ymm0 = 0.0 (for zeroing and temporary)

	# --- 1. Zero-initialize y[0..n-1] ---
	movq %rbx, %r11		# r11 = n
	movq %r15, %r10		# r10 = current y pointer (start at base)
	movq %rbx, %r9
	shrq $2, %r9		# r9 = n / 4 (vector count)

.L_zero_y_vec:
	testq %r9, %r9
	jz .L_zero_y_scalar
	vmovups %ymm0, (%r10)
	addq $32, %r10
	decq %r9
	jnz .L_zero_y_vec

.L_zero_y_scalar:
	andq $3, %r11		# r11 = n % 4
.L_zero_y_scalar_loop:
	testq %r11, %r11
	jz .L_outer_start
	vmovsd %xmm0, (%r10)
	addq $8, %r10
	decq %r11
	jnz .L_zero_y_scalar_loop

.L_outer_start:
	movq $0, %rax		# rax = i (outer loop counter)

.L_outer:
	cmpq %r12, %rax
	je .L_finish

	# Calculate row base for A: A + i * n * 8
	movq %rbx, %r8
	imulq %rax, %r8		# r8 = i * n
	shlq $3, %r8		# r8 = i * n * 8 (bytes)
	leaq (%r13, %r8), %r8	# r8 = pointer to A[i*n]

	# --- 2. Compute dot product: tmp[i] = sum(A[i*n+j] * x[j]) ---
	vxorps %ymm1, %ymm1, %ymm1	# ymm1 = 0.0 (accumulator)
	movq %r8, %r11		# r11 = current A pointer
	movq %r14, %r10		# r10 = current x pointer
	movq %rbx, %r9
	shrq $2, %r9		# r9 = n / 4

.L_dot_vec:
	testq %r9, %r9
	jz .L_dot_scalar
	vmovupd (%r11), %ymm2
	vmovupd (%r10), %ymm3
	addq $32, %r11
	addq $32, %r10
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm1, %ymm3, %ymm1
	decq %r9
	jnz .L_dot_vec

.L_dot_scalar:
	movq %rbx, %r9
	andq $3, %r9		# r9 = n % 4
.L_dot_scalar_loop:
	testq %r9, %r9
	jz .L_dot_reduce
	vmovsd (%r11), %xmm4
	vmovsd (%r10), %xmm5
	addq $8, %r11
	addq $8, %r10
	vmulsd %xmm4, %xmm5, %xmm5
	vaddsd %xmm1, %xmm5, %xmm1
	decq %r9
	jnz .L_dot_scalar_loop

.L_dot_reduce:
	# Horizontal sum of ymm1 (4 doubles) -> xmm1 (1 double)
	vextractf128 $1, %ymm1, %xmm2	# xmm2 = upper 128 bits of ymm1
	vaddpd %xmm2, %xmm1, %xmm1		# xmm1 = lower 128 bits + upper 128 bits
	vshufpd $1, %xmm1, %xmm1, %xmm2	# xmm2 = [d1, d0] (swapped from [d0, d1])
	vaddpd %xmm1, %xmm2, %xmm1		# xmm1 = d0 + d1 (final scalar sum)

	# Store result to tmp[i]
	vmovsd %xmm1, (%rbp, %rax, 8)

	# --- 3. Update y: y[j] += A[i*n+j] * tmp[i] ---
	# Reload A row pointer
	leaq (%r13, %r8), %r11	# r11 = pointer to A[i*n]
	movq %r15, %r10		# r10 = pointer to y[0] (base)
	vbroadcastsd %xmm1, %ymm1	# ymm1 = broadcast of tmp[i]

.L_y_vec:
	movq %rbx, %r9
	shrq $2, %r9		# r9 = n / 4
.L_y_vec_loop:
	testq %r9, %r9
	jz .L_y_scalar
	vmovupd (%r11), %ymm2
	vmovupd (%r10), %ymm3
	addq $32, %r11
	addq $32, %r10
	vmulpd %ymm2, %ymm1, %ymm2
	vaddpd %ymm3, %ymm2, %ymm3
	vmovups %ymm3, -32(%r10)	# Store back to y
	decq %r9
	jnz .L_y_vec_loop

.L_y_scalar:
	movq %rbx, %r9
	andq $3, %r9		# r9 = n % 4
.L_y_scalar_loop:
	testq %r9, %r9
	jz .L_outer_next
	vmovsd (%r11), %xmm4
	vmovsd (%r10), %xmm5
	addq $8, %r11
	addq $8, %r10
	vmulsd %xmm4, %xmm1, %xmm4
	vaddsd %xmm5, %xmm4, %xmm5
	vmovsd %xmm5, -8(%r10)
	decq %r9
	jnz .L_y_scalar_loop

.L_outer_next:
	incq %rax
	jmp .L_outer

.L_finish:
	# Epilogue
	addq $8, %rsp
	popq %r11
	popq %rbx
	popq %r12
	popq %r13
	popq %r14
	popq %r15
	popq %rbp
	ret

	.size atax, .-atax
