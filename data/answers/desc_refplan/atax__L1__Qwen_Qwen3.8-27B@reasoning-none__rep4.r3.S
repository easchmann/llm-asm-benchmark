	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Compute r14 = n rounded down to multiple of 4
	mov		%rsi, %r14
	and		$-4, %r14

	# Clear y: set every element of y to 0
	# Vector part: j from 0 while j < r14, step 4
	vxorpd	%ymm0, %ymm0, %ymm0
	mov		%rsi, %r10
	leaq	(%r8), %rax
	cmp		%r14, %r10
	jg	.Ldone_clear_y_vec
.Lclear_y_vec:
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$4, %r10
	cmp		%r14, %r10
	jle	.Lclear_y_vec
.Ldone_clear_y_vec:
	# Scalar part: j from r14 to n-1
	mov		%r14, %r10
	cmp		%rsi, %r10
	jge	.Ldone_clear_y
.Lclear_y:
	mov		%r10, %rax
	shlq	$3, %rax
	vmovsd	%xmm0, (%r8,%rax)
	incq	%r10
	cmp		%rsi, %r10
	jl	.Lclear_y
.Ldone_clear_y:

	# Main row loop
	# rdx = A (current row pointer), r9 = tmp (current element pointer)
	# rdi = m (remaining rows)
	cmp		$0, %rdi
	je	.Ldone_all_rows

.Lrow_loop:
	# ---- Compute dot product: s = sum_j A[i][j] * x[j] ----
	vxorpd	%ymm0, %ymm0, %ymm0   # ymm0 = 0 (accumulator for vector dot product)
	mov		%rcx, %r12             # r12 = x
	leaq	(%rdx), %rax
	cmp		%r14, %rax
	jg	.Ldone_dot_vec
.Ldot_vec:
	vmovupd	(%rax), %ymm1
	vmovupd	(%r12), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %r12
	cmp		%r14, %rax
	jle	.Ldot_vec
.Ldone_dot_vec:

	# Horizontal sum of the four lanes in ymm0
	# Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# Now xmm0 lower 128 has (lane0+lane2), (lane1+lane3)
	# Add upper 64 to lower 64 of the 128-bit part
	movhlps	%xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	# Now xmm0 lower 64 bits = sum of all four lanes

	# Scalar dot product for remaining j from r14 to n-1
	mov		%r14, %r10
	cmp		%rsi, %r10
	jge	.Ldone_dot
.Ldot:
	mov		%r10, %rax
	shlq	$3, %rax
	vmovsd	(%rdx,%rax), %xmm1
	vmovsd	(%rcx,%rax), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r10
	cmp		%rsi, %r10
	jl	.Ldot
.Ldone_dot:

	# Store s to tmp[i]
	movsd	%xmm0, (%r9)

	# ---- Update y[j] += A[i][j] * s for all j ----
	# Broadcast s (from tmp[i]) to ymm1
	vbroadcastsd	(%r9), %ymm1
	leaq	(%rdx), %rax
	leaq	(%r8), %rcx
	cmp		%r14, %rax
	jg	.Ldone_update_vec
.Lupdate_vec:
	vmovupd	(%rax), %ymm2
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx)
	addq	$32, %rax
	addq	$32, %rcx
	cmp		%r14, %rax
	jle	.Lupdate_vec
.Ldone_update_vec:

	# Scalar update for remaining j from r14 to n-1
	mov		%r14, %r10
	cmp		%rsi, %r10
	jge	.Ldone_update
.Lupdate:
	mov		%r10, %rax
	shlq	$3, %rax
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vmovsd	(%r8,%rax), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r8,%rax)
	incq	%r10
	cmp		%rsi, %r10
	jl	.Lupdate
.Ldone_update:

	# Advance pointers and loop
	# rdx += 8*n
	mov		%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %rdx
	# r9 += 8
	addq	$8, %r9
	# rdi -= 1
	decq	%rdi
	jne	.Lrow_loop

.Ldone_all_rows:
	vzeroupper
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size atax, .-atax
