# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# double dot(long n, const double *x, const double *y)
#
# Arguments: n in %rdi, x in %rsi, y in %rdx; returns dot product in %xmm0.
#
# Strategy:
#   1) Vector loop: floor(n/4)*4 elements, 4 doubles per iteration (AVX 256-bit),
#      accumulates per-lane partial sums in %ymm2.
#   2) Scalar loop: the remaining n mod 4 elements, accumulated in %xmm0.
#   3) Horizontal reduction of the 4 lanes, then add the scalar sum ONCE,
#      leaving the final result in %xmm0.
#
# Only call-clobbered registers are used, so no prologue/epilogue is needed.

	.text
	.globl dot
	.type  dot, @function
dot:
	vxorpd  %ymm2, %ymm2, %ymm2     # vector accumulator (4 lanes) = 0
	vxorpd  %xmm0, %xmm0, %xmm0     # scalar accumulator = 0
	mov     %rdi,  %r10             # r10 = original n (save before masking)
	and     $-4,   %rdi             # rdi = vector limit = n & ~3
	xor     %eax,  %eax             # rax = element index = 0

.Lvector_loop:
	cmp     %rdi, %rax              # index < n & ~3 ?
	jae     .Ltail
	vmovupd (%rsi,%rax,8), %ymm0    # load 4 doubles of x
	vmulpd  (%rdx,%rax,8), %ymm0, %ymm0  # * 4 doubles of y
	vaddpd  %ymm0, %ymm2, %ymm2     # accumulate into ymm2
	add     $4, %rax
	jmp     .Lvector_loop

.Ltail:                                 # here rax == n & ~3
	cmp     %r10, %rax              # index < n ?
	jae     .Lreduce
	vmovsd  (%rsi,%rax,8), %xmm1    # one double of x
	vmulsd  (%rdx,%rax,8), %xmm1, %xmm1  # * matching double of y
	vaddsd  %xmm1, %xmm0, %xmm0     # accumulate into scalar sum
	inc     %rax
	jmp     .Ltail

.Lreduce:
	# ymm2 = [a0, a1, a2, a3], xmm0 = scalar tail sum s.
	# Step 1: bring the upper 128 bits down.
	vextractf128 $1, %ymm2, %xmm1   # xmm1 = [a2, a3]
	# Step 2: pairwise adds -> xmm1 = [a0+a2, a1+a3]
	vaddpd  %xmm2, %xmm1, %xmm1
	# Step 3: move the high lane (a1+a3) into the low lane.
	vunpckhpd %xmm1, %xmm1, %xmm1   # xmm1 = [a1+a3, a1+a3]
	# Step 4: low lane = (a0+a2) + (a1+a3) = sum of all four lanes.
	vaddsd  %xmm1, %xmm2, %xmm1
	# Step 5: add the scalar tail sum s exactly once.
	vaddsd  %xmm1, %xmm0, %xmm0     # result = s + a0+a1+a2+a3
	vzeroupper
	ret

	.size dot, .-dot

	.section .note.GNU-stack,"",@progbits
