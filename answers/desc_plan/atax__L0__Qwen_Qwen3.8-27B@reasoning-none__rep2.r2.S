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
	pushq  %r10
	pushq  %r11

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
	addq   $32, %r10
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
	movq   %r11, %rcx
	imulq  %rax, %rcx     # i * n
	shlq   $3, %rcx       # i * n * 8
	lea    (%r14,%rcx), %r10   # r10 = row_A

	# ------------------------------------------------------------------
	# Compute tmp[i] = dot(A[i], x)
	# ------------------------------------------------------------------
	vxorpd %xmm0, %xmm0, %xmm0   # accumulator = 0.0
	movq   $0, %r11             # will reuse as j? No, need separate.
	# Use a different register for j in dot product
	# Let's use %r10 for row_A (already set), and use another register for j
	# We'll use %r8 as j counter (caller-saved, we can clobber)

	movq   $0, %r8            # j = 0
.Ldot_loop:
	cmpq   %r13, %r8
	je     .Ldot_done

	# Load A[i][j] = *(row_A + j*8)
	movsd  (%r10,%r8,8), %xmm1
	# Load x[j]
	movsd  (%r15,%r8,8), %xmm2
	# acc += A * x
	vmulpd %xmm2, %xmm1, %xmm3
	vaddpd %xmm3, %xmm0, %xmm0

	incq   %r8
	jmp    .Ldot_loop

.Ldot_done:
	# Store tmp[i]
	movsd  %xmm0, (%rbp,%r11,8)

	# ------------------------------------------------------------------
	# Update y: y[j] += A[i][j] * tmp[i]  for j = 0..n-1
	# ------------------------------------------------------------------
	# Use vectorized update with 8 doubles at a time
	vbroadcastsd (%rbp,%r11,8), %ymm0   # ymm0 = tmp[i] broadcast

	movq   %r13, %rax         # full_blocks = n / 8
	shrq   $3, %rax
	movq   $0, %rcx           # block index

.Ly_vec_loop:
	cmpq   %rax, %rcx
	je     .Ly_scalar
	movq   %rcx, %rdx
	shlq   $5, %rdx           # rcx * 64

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
	# Handle remainder
	movq   %r13, %rax
	movq   %r13, %rcx
	shrq   $3, %rcx
	imulq  $8, %rcx           # full_count * 8
	subq   %rcx, %rax         # rem = n - full_count*8
	cmpq   $0, %rax
	je     .Louter_next

	movq   %rcx, %r8          # start index for remainder
.Ly_scalar_loop:
	movq   %rcx, %rax         # current j (full_count*8)
	# Wait, we need to track j. Let me redo this.
	# Actually, let's just compute the start index and loop
	# start = full_blocks * 8
	movq   %r13, %rax
	shrq   $3, %rax
	imulq  $8, %rax           # start = (n/8)*8
	cmpq   %r13, %rax
	je     .Louter_next
.Ly_scalar_inner:
	# y[rax] += A[row_A + rax*8] * tmp[i]
	movsd  (%r10,%rax,8), %xmm1
	vmulsd (%rbp,%r11,8), %xmm1
	addsd  %xmm1, (%rbx,%rax,8)
	incq   %rax
	cmpq   %r13, %rax
	jl     .Ly_scalar_inner

.Louter_next:
	incq   %r11
	jmp    .Louter

.Ldone_outer:
	# Restore callee-saved registers
	popq   %r11
	popq   %r10
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	popq   %rbp
	popq   %rbx
	ret

	.size atax, .-atax
