	.text
	.globl dot
	.type  dot, @function

dot:
	# %rdi = n, %rsi = x, %rdx = y
	# Returns result in %xmm0

	mov     %rdi, %rcx
	and     $15, %rcx             # rcx = n % 16 (remainder)
	mov     %rdi, %rax
	shr     $4, %rax              # rax = n / 16 (number of 16-element groups)

	# Initialize four YMM accumulators and one scalar accumulator
	vpxor   %ymm0, %ymm0, %ymm0
	vpxor   %ymm1, %ymm1, %ymm1
	vpxor   %ymm2, %ymm2, %ymm2
	vpxor   %ymm3, %ymm3, %ymm3
	vxorpd  %xmm4, %xmm4, %xmm4

	test    %rax, %rax
	je      .Ltail

.Lmain:
	# Group 0: elements [0..3]
	vmovupd (%rsi),        %ymm5
	vmovupd (%rdx),        %ymm6
	vmulpd  %ymm6, %ymm5,  %ymm5
	vaddpd  %ymm5, %ymm0,  %ymm0

	# Group 1: elements [4..7]
	vmovupd 32(%rsi),      %ymm5
	vmovupd 32(%rdx),      %ymm6
	vmulpd  %ymm6, %ymm5,  %ymm5
	vaddpd  %ymm5, %ymm1,  %ymm1

	# Group 2: elements [8..11]
	vmovupd 64(%rsi),      %ymm5
	vmovupd 64(%rdx),      %ymm6
	vmulpd  %ymm6, %ymm5,  %ymm5
	vaddpd  %ymm5, %ymm2,  %ymm2

	# Group 3: elements [12..15]
	vmovupd 96(%rsi),      %ymm5
	vmovupd 96(%rdx),      %ymm6
	vmulpd  %ymm6, %ymm5,  %ymm5
	vaddpd  %ymm5, %ymm3,  %ymm3

	add     $128, %rsi            # advance by 16 doubles
	add     $128, %rdx
	dec     %rax
	jne     .Lmain

	# Reduce four YMM accumulators into one XMM
	vaddpd  %ymm1, %ymm0, %ymm0
	vaddpd  %ymm3, %ymm2, %ymm2
	vaddpd  %ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm5
	vaddpd  %xmm5, %xmm0, %xmm0

	# Scalar tail: process remaining elements (0 to 15)
.Ltail:
	test    %rcx, %rcx
	je      .Ldone

.Ltail_loop:
	vmovsd  (%rsi), %xmm5
	vmulsd  (%rdx), %xmm5
	vaddsd  %xmm5, %xmm0, %xmm0
	add     $8, %rsi
	add     $8, %rdx
	dec     %rcx
	jne     .Ltail_loop

.Ldone:
	ret

	.size dot, .-dot
