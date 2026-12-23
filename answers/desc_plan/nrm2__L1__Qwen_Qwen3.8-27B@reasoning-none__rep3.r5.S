	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x
	mov     r8, rdi           # r8 = n
	mov     r9, rsi           # r9 = x (pointer)

	# Compute number of 4-element vectors and remainder
	# r10 = n / 4 (loop count)
	# r11 = n % 4 (remainder)
	mov     r10, r8
	shr     r10, $2           # r10 = n / 4
	mov     r11, r8
	and     r11, $3           # r11 = n % 4

	# Initialize vector accumulator to zero
	vpxor   ymm0, ymm0, ymm0

	# Main vector loop: process 4 doubles at a time
	test    r10, r10
	jz      .Lno_vec_loop

.Lvec_loop:
	vmovupd ymm1, (r9)        # load 4 doubles
	vmulpd  ymm1, ymm1, ymm1  # square each
	vaddpd  ymm0, ymm0, ymm1  # accumulate
	add     r9, $32           # advance pointer by 4*8 bytes
	dec     r10
	jnz     .Lvec_loop

.Lno_vec_loop:
	# Reduce ymm0 (4 doubles) to a scalar in xmm1
	# ymm0 layout: [a0, a1, a2, a3] (low to high)
	# xmm1 will get low 128 bits: [a0, a1]
	vmovupd xmm1, ymm0        # xmm1 = [a0, a1]
	# xmm2 will get high 128 bits: [a2, a3]
	vextractf128 xmm2, ymm0, $1  # xmm2 = [a2, a3]
	# Add: xmm1 = [a0+a2, a1+a3]
	vaddpd  xmm1, xmm1, xmm2
	# Now we need to add the two lanes of xmm1: (a0+a2) + (a1+a3)
	# Get high 64 bits of xmm1 into xmm2 (as scalar)
	vmovhlps xmm2, xmm1, xmm1  # xmm2 = [a1+a3] (in low 64 bits)
	# Add scalar
	vaddsd  xmm1, xmm1, xmm2   # xmm1 low 64 bits = total sum

	# Set scalar accumulator in xmm2
	movsd   xmm2, xmm1        # xmm2 = current sum

	# Process remainder elements (0 to 3)
	test    r11, r11
	jz      .Ldone_rem

.Lrem_loop:
	movsd   xmm3, (r9)        # load one double
	mulsd   xmm3, xmm3        # square it
	addsd   xmm2, xmm3        # add to accumulator
	add     r9, $8            # advance pointer by 8 bytes
	dec     r11
	jnz     .Lrem_loop

.Ldone_rem:
	# Compute square root and return in xmm0
	sqrtsd  xmm0, xmm2
	ret
	.size nrm2, .-nrm2
