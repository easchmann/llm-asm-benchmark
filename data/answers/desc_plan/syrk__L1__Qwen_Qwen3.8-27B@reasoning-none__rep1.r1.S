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
	pushq   %rbx
	pushq   %rax
	pushq   %rdx
	pushq   %rcx
	pushq   %r8
	pushq   %r9
	pushq   %r15
	# Save xmm0 (alpha) and xmm1 (beta)
	# But we'll keep them in xmm0/xmm1 throughout if possible.
	# Actually, we clobber xmm0-xmm7. xmm8-15 are available.
	# Let's just use xmm8-15 for constants and accumulators to avoid stack saves for FP.
	# But SysV ABI: xmm0-7 are caller-saved. We can clobber them.
	# We need to preserve alpha and beta.
	# Move alpha to xmm8, beta to xmm9.
	vmovsd  %xmm0, %xmm8      # xmm8 = alpha
	vmovsd  %xmm1, %xmm9      # xmm9 = beta

	# Move args to callee-saved
	movq    %rdi, %r14        # n
	movq    %rsi, %r13        # m
	movq    %rax, %r12        # C
	movq    %r8,  %r11        # A

	# Precompute m/4 and m%4
	movq    %r13, %r9
	shrq    $2, %r9           # r9 = m >> 2 = m/4
	movq    %r13, %r10
	andq    $3, %r10          # r10 = m & 3 = m%4

	# Outer loop: i = 0 to n-1
	movq    $0, %rbx
.Louter:
	cmpq    %r14, %rbx
	jge     .Louter_end

	# C_i_base = C + i*n*8
	movq    %rbx, %rax
	imulq   %r14, %rax
	shlq    $3, %rax          # *8
	lea     (%r12,%rax), %rdx # rdx = C_i_base

	# A_i_base = A + i*m*8
	movq    %rbx, %rax
	imulq   %r13, %rax
	shlq    $3, %rax          # *8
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
	vxorpd  %xmm10, %xmm10
	vmovapd %xmm10, %ymm10    # ymm10 = 0

	# Scalar remainder accumulator: xmm11
	vxorpd  %xmm11, %xmm11

	# Vector loop: process 4 doubles per iteration
	movq    $0, %rax           # rax = k (number of 4-double chunks processed)
	movq    %r9, %r15          # r15 = m/4 (loop count)
.Lkvec:
	cmpq    %r15, %rax
	jge     .Lkvec_end

	# offset = rax * 32
	shlq    $5, %rax           # NO! rax is the counter, we can't modify it.
	# Let's use a different register for offset.
	# Actually, let's use rax as counter, and compute offset on the fly.
	# lea (%rcx,%r12,32) won't work because scale must be 1,2,4,8.
	# We need to multiply by 32.
	# Use: movq %rax, %r12; shlq $5, %r12
	movq    %rax, %r12
	shlq    $5, %r12          # r12 = rax * 32

	# Load A[i][k..k+3]
	vmovapd (%rcx,%r12), %ymm2
	# Load A[j][k..k+3]
	vmovapd (%rdi,%r12), %ymm3
	vmulpd  %ymm3, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm10, %ymm10

	incq    %rax
	jmp     .Lkvec

.Lkvec_end:
	# rax = m/4
	# Remainder: r10 elements (0 to 3)
	# Base offset for remainder: (m/4) * 32 bytes
	# We can use r9 (m/4) to compute offset.
	movq    %r9, %rax
	shlq    $5, %rax          # rax = (m/4) * 32

	# Loop over rem elements
	movq    $0, %r12          # r12 = rem counter
.Lrem_loop:
	cmpq    %r10, %r12
	jge     .Lrem_loop_end

	# offset = rax + r12*8
	lea     (%rax,%r12,8), %r15

	# Load A[i][rem_base + r12]
	movsd   (%rcx,%r15), %xmm2
	# Load A[j][rem_base + r12]
	movsd   (%rdi,%r15), %xmm3
	vmulsd  %xmm3, %xmm2, %xmm2
	vaddsd  %xmm2, %xmm11, %xmm11

	incq    %r12
	jmp     .Lrem_loop

.Lrem_loop_end:
	# ymm10 has vector sum, xmm11 has scalar remainder sum
	# Horizontal sum ymm10
	# Extract high 128 bits
	vextractf128 %xmm2, %ymm10, 1
	# Low 128 bits are in xmm10 (lower part of ymm10)
	vaddpd   %xmm2, %xmm10, %xmm10
	# Now xmm10 has [s0+s2, s1+s3, s0+s2, s1+s3]
	# Shuffle to swap lower two lanes?
	# We want to add lane 0 and lane 1.
	# vshufpd $0x01, %xmm10, %xmm10, %xmm2
	# xmm2 will be [s1+s3, s1+s3, s1+s3, s1+s3]
	vshufpd  $0x01, %xmm10, %xmm10, %xmm2
	vaddpd   %xmm2, %xmm10, %xmm10
	# Now xmm10[0] = s0+s1+s2+s3
	# Add scalar remainder
	vaddsd   %xmm11, %xmm10, %xmm10

	# Update C[i][j]: C[i][j] = beta * C[i][j] + alpha * dot
	# dot is in xmm10
	# alpha is in xmm8, beta is in xmm9
	movsd    (%rax), %xmm2    # Load C[i][j]
	vmulpd   %xmm9, %xmm2, %xmm2      # beta * C[i][j]
	vmulsd   %xmm8, %xmm10, %xmm10    # alpha * dot
	vaddsd   %xmm10, %xmm2, %xmm2     # beta*C + alpha*dot
	movsd    %xmm2, (%rax)             # Store back

	# Increment j
	incq    %r8
	jmp     .Linner

.Linner_end:
	# Increment i
	incq    %rbx
	jmp     .Louter

.Louter_end:
	# Epilogue
	leave
	ret

	.size syrk, .-syrk
