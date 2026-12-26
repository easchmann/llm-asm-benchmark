	.text
	.globl syrk
	.type syrk, @function
	.p2align 4

syrk:
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %r11
	pushq   %r10
	pushq   %r9
	pushq   %rbx
	pushq   %rax
	pushq   %rdx
	pushq   %rcx
	pushq   %r8

	# Save xmm0 (alpha) and xmm1 (beta) into xmm14 and xmm15
	vmovsd  %xmm0, %xmm14
	vmovsd  %xmm1, %xmm15

	# Move args to callee-saved registers
	movq    %rdi, %r14        # n
	movq    %rsi, %r13        # m
	movq    %rax, %r12        # C
	movq    %r8,  %r11        # A

	# Precompute m/4 and m%4
	movq    %r13, %r10
	shrq    $2, %r10          # r10 = m / 4
	movq    %r13, %r9         # r9 = m % 4
	andq    $3, %r9

	# Outer loop: i = 0 to n-1
	movq    $0, %rbx
.Louter:
	cmpq    %r14, %rbx
	jge     .Louter_end

	# C_i_base = C + i*n*8
	movq    %rbx, %rax
	imulq   %r14, %rax
	shlq    $3, %rax
	lea     (%r12,%rax), %rdx # rdx = C_i_base

	# A_i_base = A + i*m*8
	movq    %rbx, %rax
	imulq   %r13, %rax
	shlq    $3, %rax
	lea     (%r11,%rax), %rcx # rcx = A_i_base

	# Inner loop: j = 0 to i
	movq    $0, %r8
.Linner:
	cmpq    %rbx, %r8
	jg      .Linner_end

	# C_ij = C_i_base + j*8
	movq    %r8, %rax
	shlq    $3, %rax
	lea     (%rdx,%rax), %rax # rax = &C[i][j]

	# A_j_base = A + j*m*8
	movq    %r8, %rdi
	imulq   %r13, %rdi
	shlq    $3, %rdi
	lea     (%r11,%rdi), %rdi # rdi = A_j_base

	# Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
	# Vector accumulator: ymm10
	vpxor   %ymm10, %ymm10, %ymm10
	# Scalar remainder accumulator: xmm11
	vpxor   %xmm11, %xmm11, %xmm11

	# Vector loop: process 4 doubles per iteration
	movq    $0, %rax           # rax = chunk index
.Lkvec:
	cmpq    %r10, %rax
	jge     .Lkvec_end

	# offset = rax * 32
	movq    %rax, %r12
	shlq    $5, %r12          # r12 = rax * 32

	# Load A[i][k..k+3]
	vmovupd (%rcx,%r12), %ymm2
	# Load A[j][k..k+3]
	vmovupd (%rdi,%r12), %ymm3
	vmulpd  %ymm3, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm10, %ymm10

	incq    %rax
	jmp     .Lkvec

.Lkvec_end:
	# Remainder: r9 elements (0 to 3)
	# Base offset for remainder: (m/4) * 32 bytes
	movq    %r10, %rax
	shlq    $5, %rax          # rax = (m/4) * 32

	# Loop over rem elements
	movq    $0, %r12          # r12 = rem counter
.Lrem_loop:
	cmpq    %r9, %r12
	jge     .Lrem_loop_end

	# offset = rax + r12*8
	lea     (%rax,%r12,8), %r15

	# Load A[i][rem_base + r12]
	vmovsd  (%rcx,%r15), %xmm2
	# Load A[j][rem_base + r12]
	vmovsd  (%rdi,%r15), %xmm3
	vmulsd  %xmm3, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm11, %xmm11

	incq    %r12
	jmp     .Lrem_loop

.Lrem_loop_end:
	# ymm10 has vector sum, xmm11 has scalar remainder sum
	# Horizontal sum ymm10
	# Extract high 128 bits
	vextractf128 $1, %ymm10, %xmm2
	# Low 128 bits are in xmm10 (lower part of ymm10)
	vaddpd   %xmm2, %xmm10, %xmm10
	# Now xmm10 has [s0+s2, s1+s3, s0+s2, s1+s3]
	# Shuffle to swap lower two lanes
	vshufpd  $0x01, %xmm10, %xmm10, %xmm2
	vaddpd   %xmm2, %xmm10, %xmm10
	# Now xmm10[0] = s0+s1+s2+s3
	# Add scalar remainder
	vaddsd   %xmm11, %xmm10, %xmm10

	# Update C[i][j]: C[i][j] = beta * C[i][j] + alpha * dot
	# dot is in xmm10
	# alpha is in xmm14, beta is in xmm15
	vmovsd   (%rax), %xmm2    # Load C[i][j]
	vmulsd   %xmm15, %xmm2, %xmm2      # beta * C[i][j]
	vmulsd   %xmm14, %xmm10, %xmm10    # alpha * dot
	vaddsd   %xmm10, %xmm2, %xmm2     # beta*C + alpha*dot
	vmovsd   %xmm2, (%rax)             # Store back

	# Increment j
	incq    %r8
	jmp     .Linner

.Linner_end:
	# Increment i
	incq    %rbx
	jmp     .Louter

.Louter_end:
	# Epilogue
	popq    %r8
	popq    %rcx
	popq    %rdx
	popq    %rax
	popq    %rbx
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15
	ret

	.size syrk, .-syrk
