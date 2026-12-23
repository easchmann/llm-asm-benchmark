	.text
	.globl mvt
	.type mvt, @function

# Function: void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V ABI:
#   rdi: n
#   rsi: x1
#   rdx: x2
#   rcx: y_1
#   r8:  y_2
#   r9:  A

mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12	# r12 = n
	movq	%r9,  %r13	# r13 = A
	movq	%rsi, %r14	# r14 = x1
	movq	%rdx, %r15	# r15 = x2
	movq	%rcx, %rbx	# rbx = y_1
	movq	%r8,  %r11	# r11 = y_2

	testq	%r12, %r12
	jle	.Ldone

	# stride = n * 8
	movq	%r12, %rax
	shlq	$3, %rax
	movq	%rax, %r10	# r10 = stride

	movq	$0, %r9		# r9 = i (outer loop index)

.Louter:
	# --- Part 1: x1[i] += dot(A[i][*], y_1[*]) ---
	# Pointer to start of row i in A
	movq	%r9, %rax
	mulq	%r10		# rax = i * stride
	addq	%r13, %rax	# rax = &A[i][0]

	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = accumulator for main loop
	vxorpd	%xmm1, %xmm1, %xmm1	# xmm1 = accumulator for tail

	movq	%rax, %rsi	# rsi = ptr to A[i][0]
	movq	%rbx, %r8		# r8 = ptr to y_1[0]
	movq	%r12, %rcx		# rcx = n
	shrq	$2, %rcx		# rcx = n / 4
	movq	%r12, %rax		# rax = n
	andq	$3, %rax		# rax = n % 4

.Lmain_x1:
	cmpq	$0, %rcx
	je	.Ltail_x1
	vmovupd	(%rsi), %ymm0
	vmovupd	(%r8),  %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	$32, %rsi
	addq	$32, %r8
	decq	%rcx
	jne	.Lmain_x1

.Ltail_x1:
	cmpq	$0, %rax
	je	.Lend_x1
	# rax holds the number of remaining elements (1, 2, or 3)
	movq	%rax, %rcx	# rcx = count
.Ltail_x1_loop:
	vmovsd	(%rsi), %xmm2
	vmovsd	(%r8),  %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %rsi
	addq	$8, %r8
	decq	%rcx
	jne	.Ltail_x1_loop

.Lend_x1:
	# Horizontal sum ymm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm2
	# Now xmm2 has [a+c, b+d]
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm2
	# Now xmm2 has [a+b+c+d, a+b+c+d]
	# Add tail sum (xmm1) to the result
	vaddsd	%xmm1, %xmm2, %xmm2
	# Add to x1[i]
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r14, %rax), %rax
	vaddsd	%xmm2, (%rax), %xmm2
	movsd	%xmm2, (%rax)

	# --- Part 2: x2[i] += dot(A[*][i], y_2[*]) ---
	# A[k][i] = A + k * stride + i * 8
	# Base address for column i: r13 + i * 8
	movq	%r9, %rax
	shlq	$3, %rax
	addq	%r13, %rax	# rax = &A[0][i]

	movq	%rax, %rsi	# rsi = ptr to A[0][i]
	movq	%r11, %r8		# r8 = ptr to y_2[0]
	movq	%r12, %rcx		# rcx = n (counter)
	vxorpd	%xmm1, %xmm1, %xmm1	# xmm1 = 0

.Lscalar_x2:
	testq	%rcx, %rcx
	je	.Lend_x2
	vmovsd	(%rsi), %xmm2
	vmovsd	(%r8),  %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	%r10, %rsi
	addq	$8, %r8
	decq	%rcx
	jne	.Lscalar_x2

.Lend_x2:
	# x2[i] += xmm1
	movq	%r9, %rax
	shlq	$3, %rax
	leaq	(%r15, %rax), %rax
	vaddsd	%xmm1, (%rax), %xmm1
	movsd	%xmm1, (%rax)

	# Next i
	incq	%r9
	cmpq	%r12, %r9
	jne	.Louter

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mvt, .-mvt
