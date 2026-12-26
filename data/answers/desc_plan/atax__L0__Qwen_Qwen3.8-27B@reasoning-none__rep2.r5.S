	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 ABI:
# %rdi = m
# %rsi = n
# %rdx = A
# %rcx = x
# %r8  = y
# %r9  = tmp

atax:
	# Save callee-saved registers
	pushq  %rbx
	pushq  %rbp
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	# Map arguments to registers
	movq   %rdi, %r12     # m
	movq   %rsi, %r13     # n
	movq   %rdx, %r14     # A
	movq   %rcx, %r15     # x
	movq   %r8,  %rbx     # y
	movq   %r9,  %rbp     # tmp

	# ------------------------------------------------------------------
	# Zero out y[0..n-1]
	# ------------------------------------------------------------------
	movq   %rbx, %r10     # pointer to y
	movq   %r13, %r11     # count = n
	vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0

.Lzero_vec:
	cmpq   $8, %r11
	jl     .Lzero_scalar
	vmovupd %ymm0, (%r10)
	addq   $64, %r10
	subq   $8, %r11
	jmp    .Lzero_vec

.Lzero_scalar:
	cmpq   $0, %r11
	je     .Lzero_done
.Lzero_scalar_loop:
	vmovsd %xmm0, (%r10)
	addq   $8, %r10
	decq   %r11
	jne    .Lzero_scalar_loop
.Lzero_done:

	# ------------------------------------------------------------------
	# Outer loop: for i = 0; i < m; i++
	# ------------------------------------------------------------------
	movq   $0, %r11       # i = 0

.Louter:
	cmpq   %r12, %r11
	jge    .Ldone_outer

	# Compute row pointer: row_A = A + i * n * 8
	movq   %r13, %rax
	imulq  %r11, %rax     # i * n
	shlq   $3, %rax       # i * n * 8
	lea    (%r14,%rax), %r10   # r10 = row_A

	# ------------------------------------------------------------------
	# Compute tmp[i] = dot(A[i], x)
	# ------------------------------------------------------------------
	vxorpd %xmm0, %xmm0, %xmm0   # accumulator = 0.0
	movq   $0, %r8            # j = 0

.Ldot_loop:
	cmpq   %r13, %r8
	je     .Ldot_done

	# Load A[i][j] = *(row_A + j*8)
	vmovsd (%r10,%r8,8), %xmm1
	# Load x[j]
	vmovsd (%r15,%r8,8), %xmm2
	# acc += A * x
	vmulsd %xmm2, %xmm1, %xmm3
	vaddsd %xmm3, %xmm0, %xmm0

	incq   %r8
	jmp    .Ldot_loop

.Ldot_done:
	# Store tmp[i]
	vmovsd %xmm0, (%rbp,%r11,8)

	# ------------------------------------------------------------------
	# Update y: y[j] += A[i][j] * tmp[i]  for j = 0..n-1
	# ------------------------------------------------------------------
	vbroadcastsd (%rbp,%r11,8), %ymm0   # ymm0 = tmp[i] broadcast

	# Vector part: process 8 doubles at a time
	movq   %r13, %rax         # full_blocks = n / 8
	shrq   $3, %rax
	movq   $0, %rcx           # block index

.Ly_vec_loop:
	cmpq   %rax, %rcx
	je     .Ly_scalar
	# offset = rcx * 64
	movq   %rcx, %rdx
	shlq   $6, %rdx

	# Load 8 doubles from row_A
	vmovupd (%r10,%rdx), %ymm1
	# Load 8 doubles from y
	vmovupd (%rbx,%rdx), %ymm2
	# y += A * tmp[i]
	vmulpd %ymm0, %ymm1, %ymm1
	vaddpd %ymm2, %ymm1, %ymm1
	# Store back
	vmovupd %ymm1, (%rbx,%rdx)

	incq   %rcx
	jmp    .Ly_vec_loop

.Ly_scalar:
	# Handle remainder: elements from (n/8)*8 to n-1
	movq   %r13, %rax
	shrq   $3, %rax
	shlq   $3, %rax           # start = (n/8) * 8
	cmpq   %r13, %rax
	je     .Louter_next

.Ly_scalar_inner:
	# y[rax] += A[row_A + rax*8] * tmp[i]
	# Load A[i][rax]
	vmovsd (%r10,%rax,8), %xmm1
	# Multiply by tmp[i]
	vmulsd (%rbp,%r11,8), %xmm1, %xmm1
	# Load y[rax]
	vmovsd (%rbx,%rax,8), %xmm2
	# Add to y[rax]
	vaddsd %xmm1, %xmm2, %xmm2
	# Store back
	vmovsd %xmm2, (%rbx,%rax,8)

	incq   %rax
	cmpq   %r13, %rax
	jl     .Ly_scalar_inner

.Louter_next:
	incq   %r11
	jmp    .Louter

.Ldone_outer:
	# Restore callee-saved registers
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbp
	popq   %rbx
	ret

	.size atax, .-atax
