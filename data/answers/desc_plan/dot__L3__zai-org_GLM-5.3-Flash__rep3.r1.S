# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# double dot(long n, const double *x, const double *y)
#
# Arguments:   n in %rdi, x in %rsi, y in %rdx
# Returns:     dot product in %xmm0[63:0]
#
# Strategy: main loop processes floor(n/4)*4 elements with AVX (256-bit),
# scalar loop handles the n mod 4 tail, then a horizontal reduction.
# Only call-clobbered registers are used, so no prologue/epilogue.
#
# Register layout:
#   %rdi : n & ~3  (vector loop limit)
#   %r10 : original n (tail loop limit)
#   %rsi : x base pointer
#   %rdx : y base pointer
#   %rax : element index
#   %ymm2: 4-lane vector accumulator
#   %xmm0: scalar tail accumulator / final result
#   %xmm1: scratch

	.text
	.globl dot
	.type  dot, @function
dot:
	vxorpd  %ymm2, %ymm2, %ymm2      # vector accumulator = 0
	vxorpd  %xmm0, %xmm0, %xmm0      # scalar tail accumulator = 0
	mov     %rdi, %r10               # r10 = original n (must be saved
	                                 # BEFORE destroying it with the mask)
	and     $-4,   %rdi              # rdi = vec limit = n & ~3
	xor     %eax,  %eax              # index = 0

.Lvector_loop:
	cmp     %rdi, %rax
	jae     .Ltail
	vmovupd (%rsi,%rax,8), %ymm0
	vmulpd  (%rdx,%rax,8), %ymm0, %ymm0
	vaddpd  %ymm0, %ymm2, %ymm2
	add     $4, %rax
	jmp     .Lvector_loop

.Ltail:                                  # here rax == n & ~3
	cmp     %r10, %rax
	jae     .Lreduce
	vmovsd  (%rsi,%rax,8), %xmm1
	vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
	vaddsd  %xmm1, %xmm0, %xmm0
	inc     %rax
	jmp     .Ltail

.Lreduce:
	# ymm2 = [a0, a1, a2, a3], xmm0 = tail sum s
	vextractf128 $1, %ymm2, %xmm1    # xmm1 = [a2, a3]
	vaddpd  %xmm2, %xmm1, %xmm1      # xmm1 = [a0+a2, a1+a3]
	vhaddpd %xmm1, %xmm1, %xmm1      # both lanes = a0+a1+a2+a3
	vaddsd  %xmm1, %xmm0, %xmm0      # result = s + a0+a1+a2+a3
	vzeroupper
	ret

	.size dot, .-dot
