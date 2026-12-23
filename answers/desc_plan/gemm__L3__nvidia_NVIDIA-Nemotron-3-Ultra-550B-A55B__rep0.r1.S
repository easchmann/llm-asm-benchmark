.file	"gemm.S"
.text
.globl	gemm
.type	gemm, @function
gemm:
	# Prologue: save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Move arguments to callee-saved registers
	movq	%rdi, %rbx        # ni
	movq	%rsi, %rbp        # nj
	movq	%rdx, %r12        # nk
	movq	%rcx, %r13        # C
	movq	%r8,  %r14        # A
	movq	%r9,  %r15        # B

	# Broadcast alpha and beta to YMM0 and YMM1
	vbroadcastsd	%xmm0, %ymm0   # alpha
	vbroadcastsd	%xmm1, %ymm1   # beta

	# Precompute vector loop limit (nj & -4) in R9
	movq	%rbp, %r9
	andq	$-4, %r9

	# Outer loop over i (0 .. ni-1)
	xorq	%rdi, %rdi        # i = 0
.Louter_i:
	cmpq	%rbx, %rdi
	jge	.Lend_outer_i

	# Compute A_row = A + i * nk * 8
	movq	%rdi, %rax
	imulq	%r12, %rax        # i * nk
	shlq	$3, %rax          # *8
	addq	%r14, %rax
	movq	%rax, %r10        # R10 = A_row

	# Compute C_row = C + i * nj * 8
	movq	%rdi, %rax
	imulq	%rbp, %rax        # i * nj
	shlq	$3, %rax          # *8
	addq	%r13, %rax
	movq	%rax, %r11        # R11 = C_row

	# Scale C_row by beta once (vector + scalar)
	xorq	%rdx, %rdx        # j = 0
.Lscale_vec:
	cmpq	%r9, %rdx
	jge	.Lscale_vec_end

	vmovupd	(%r11,%rdx,8), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4   # C *= beta
	vmovupd	%ymm4, (%r11,%rdx,8)

	addq	$4, %rdx
	jmp	.Lscale_vec
.Lscale_vec_end:

.Lscale_scalar:
	cmpq	%rbp, %rdx
	jge	.Lscale_scalar_end

	movsd	(%r11,%rdx,8), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, (%r11,%rdx,8)

	incq	%rdx
	jmp	.Lscale_scalar
.Lscale_scalar_end:

	# Middle loop over k (0 .. nk-1)
	xorq	%rsi, %rsi        # k = 0
.Lmiddle_k:
	cmpq	%r12, %rsi
	jge	.Lend_middle_k

	# Load A[i][k] from [R10 + RSI*8], broadcast to YMM2, multiply by alpha
	vmovsd	(%r10,%rsi,8), %xmm2
	vbroadcastsd	%xmm2, %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2   # YMM2 = alpha * A[i][k]

	# Compute B_row = B + k * nj * 8
	movq	%rsi, %rax
	imulq	%rbp, %rax        # k * nj
	shlq	$3, %rax          # *8
	addq	%r15, %rax
	movq	%rax, %r8         # R8 = B_row

	# Inner vector loop over j (0 .. vector_limit-1, step 4)
	xorq	%rdx, %rdx        # j = 0
.Linner_vec:
	cmpq	%r9, %rdx
	jge	.Lend_inner_vec

	# Load C vector, FMA: C += (alpha*A) * B
	vmovupd	(%r11,%rdx,8), %ymm4
	vfmadd231pd	(%r8,%rdx,8), %ymm2, %ymm4
	vmovupd	%ymm4, (%r11,%rdx,8)

	addq	$4, %rdx
	jmp	.Linner_vec
.Lend_inner_vec:

	# Inner scalar loop over j (vector_limit .. nj-1)
.Linner_scalar:
	cmpq	%rbp, %rdx
	jge	.Lend_inner_scalar

	# Load scalar B and C
	movsd	(%r8,%rdx,8), %xmm3
	movsd	(%r11,%rdx,8), %xmm4

	# C += (alpha*A) * B   (alpha*A is in lower 64 bits of YMM2 / XMM2)
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm4

	# Store scalar C
	movsd	%xmm4, (%r11,%rdx,8)

	incq	%rdx
	jmp	.Linner_scalar
.Lend_inner_scalar:

	incq	%rsi
	jmp	.Lmiddle_k
.Lend_middle_k:

	incq	%rdi
	jmp	.Louter_i
.Lend_outer_i:

	# Epilogue: restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size	gemm, .-gemm
