	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x
	movq    r8, rdi           # r8 = n
	movq    r9, rsi           # r9 = x (pointer)

	# Compute number of 4-element vectors and remainder
	# rcx = n / 4 (loop count)
	# r10 = n % 4 (remainder)
	movq    r10, r8
	shrq    r10, $2           # r10 = n / 4 (will be our loop count)
	movq    r11, r8
	andq    r11, $3           # r11 = n % 4 (remainder)

	# Initialize vector accumulator to zero
	vpxor   ymm0, ymm0, ymm0

	# Main vector loop: process 4 doubles at a time
	testq   r10, r10
	jz      .Lno_vec_loop

.Lvec_loop:
	vmovupd ymm1, (r9)        # load 4 doubles
	vmulpd  ymm1, ymm1, ymm1  # square each
	vaddpd  ymm0, ymm0, ymm1  # accumulate
	addq    r9, $32           # advance pointer by 4*8 bytes
	decq    r10
	jnz     .Lvec_loop

.Lno_vec_loop:
	# Reduce ymm0 (4 doubles) to a scalar in xmm1
	# xmm0 low = [a0, a1], high = [a2, a3]
	vmovupd xmm1, ymm0        # xmm1 = [a0, a1]
	vextractf128 xmm2, ymm0, $1 # xmm2 = [a2, a3]
	vaddpd  xmm1, xmm1, xmm2  # xmm1 = [a0+a2, a1+a3]
	vextractf128 xmm2, xmm1, $1 # xmm2 = [a1+a3, a1+a3] (low 64 bits is a1+a3)
	vaddsd  xmm1, xmm1, xmm2  # xmm1 low = a0+a2+a1+a3

	# Set scalar accumulator in xmm2
	vmovsd  xmm2, xmm1        # xmm2 = current sum

	# Process remainder elements (0 to 3)
	testq   r11, r11
	jz      .Ldone_rem

.Lrem_loop:
	vmovsd  xmm3, (r9)        # load one double
	vmulsd  xmm3, xmm3, xmm3  # square it
	vaddsd  xmm2, xmm2, xmm3  # add to accumulator
	addq    r9, $8            # advance pointer by 8 bytes
	decq    r11
	jnz     .Lrem_loop

.Ldone_rem:
	# Compute square root and return in xmm0
	vsqrtsd xmm0, xmm2, xmm2
	ret
	.size nrm2, .-nrm2
