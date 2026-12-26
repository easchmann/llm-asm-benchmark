	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x
	movq    r8, rdi           # r8 = n
	movq    r9, rsi           # r9 = x (pointer)

	# Compute number of 4-element vectors and remainder
	movq    rcx, r8
	andq    rcx, -4           # rcx = n - (n % 4) = (n / 4) * 4
	movq    r10, r8
	andq    r10, $3           # r10 = n % 4 (remainder)

	# Initialize vector accumulator to zero
	vpxor   ymm0, ymm0, ymm0

	# Main vector loop: process 4 doubles at a time
	# Loop count is rcx / 4
	movq    r11, rcx
	shrq    r11, $2           # r11 = number of 4-element groups

	testq   r11, r11
	jz      .Lno_vec_loop

.Lvec_loop:
	vmovupd ymm1, (r9)        # load 4 doubles
	vmulpd  ymm1, ymm1, ymm1  # square each
	vaddpd  ymm0, ymm0, ymm1  # accumulate
	addq    r9, $32           # advance pointer by 4*8 bytes
	decq    r11
	jnz     .Lvec_loop

.Lno_vec_loop:
	# Reduce ymm0 (4 doubles) to a scalar in xmm1
	vmovapd xmm1, xmm0        # xmm1 = [a0, a1] (low 128 bits)
	vextractf128 xmm2, ymm0, $1 # xmm2 = [a2, a3] (high 128 bits)
	vaddpd  xmm1, xmm1, xmm2  # xmm1 = [a0+a2, a1+a3]
	vpermilpd xmm2, xmm1, $0x01 # xmm2 = [a1+a3, a1+a3]
	vaddpd  xmm1, xmm1, xmm2  # xmm1 = [a0+a2+a1+a3, ...]

	# Now xmm1 low 64 bits = sum of all 4 lanes
	# Set scalar accumulator in xmm2
	vmovsd  xmm2, xmm1        # xmm2 = current sum (low 64 bits of xmm1)

	# Process remainder elements (0 to 3)
	testq   r10, r10
	jz      .Ldone_rem

.Lrem_loop:
	vmovsd  xmm3, (r9)        # load one double
	vmulsd  xmm3, xmm3, xmm3  # square it
	vaddsd  xmm2, xmm2, xmm3  # add to accumulator
	addq    r9, $8            # advance pointer by 8 bytes
	decq    r10
	jnz     .Lrem_loop

.Ldone_rem:
	# Compute square root and return in xmm0
	vsqrtsd xmm0, xmm2, xmm2
	ret
	.size nrm2, .-nrm2
