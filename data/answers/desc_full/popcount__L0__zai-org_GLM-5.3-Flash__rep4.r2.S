# popcount(long n, const unsigned long *a, long *counts)
#
# Computes the population count (number of set bits) of each element of a
# and stores the results in counts.  Uses an AVX2 vectorized SWAR bit
# counting kernel for groups of 4 elements and a scalar SWAR kernel for
# the 0..3 element tail.
#
# NOTE: the scalar SWAR constants are loaded on BOTH paths (vector groups
# present or not) — previously the n < 4 case jumped straight to the tail
# label and used uninitialized registers, which crashed.

	.section .rodata
	.align 32
.Lb55:
	.quad 0x5555555555555555, 0x5555555555555555
.Lb33:
	.quad 0x3333333333333333, 0x3333333333333333
.Lb0f:
	.quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

	.text
	.globl popcount
	.type  popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts

	# Split n into full 4-element groups and a tail count
	movq   %rdi, %rcx            # rcx = n
	movl   %edi, %r8d
	andl   $3, %r8d              # r8 = tail element count (n & 3)
	shrq   $2, %rcx              # rcx = number of full 4-element groups

	# Load vector SWAR constants (only needed on the vector path)
	leaq   .Lb55(%rip), %rax
	vmovdqa (%rax), %ymm4        # 0x5555...
	leaq   .Lb33(%rip), %rax
	vmovdqa (%rax), %ymm5        # 0x3333...
	leaq   .Lb0f(%rip), %rax
	vmovdqa (%rax), %ymm6        # 0x0f0f...
	vpxor  %ymm2, %ymm2, %ymm2   # zero

	# ---- main loop: 4 elements per iteration ----
	testq  %rcx, %rcx
	je     .Lscalar_consts
.Lloop:
	vmovdqu (%rsi), %ymm0
	# x = x - ((x >> 1) & 0x5555...)
	vpsrlq $1, %ymm0, %ymm1
	vpand  %ymm4, %ymm1, %ymm1
	vpsubq %ymm1, %ymm0, %ymm0
	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	vpand  %ymm5, %ymm0, %ymm0
	vpsrlq $2, %ymm0, %ymm1
	vpand  %ymm5, %ymm1, %ymm1
	vpaddq %ymm1, %ymm0, %ymm0
	# x = (x + (x >> 4)) & 0x0f0f...
	vpsrlq $4, %ymm0, %ymm1
	vpaddq %ymm1, %ymm0, %ymm0
	vpand  %ymm6, %ymm0, %ymm0
	# each byte now holds the popcount of its byte; sum bytes per qword
	vpsadbw %ymm2, %ymm0, %ymm0  # yields one qword popcount per element
	vmovdqu %ymm0, (%rdx)
	addq   $32, %rsi
	addq   $32, %rdx
	decq   %rcx
	jnz    .Lloop

	# ---- scalar tail constants (loaded on both entry paths) ----
.Lscalar_consts:
	movabs $0x5555555555555555, %r9
	movabs $0x3333333333333333, %r10
	movabs $0x0f0f0f0f0f0f0f0f, %r11
	movabs $0x0101010101010101, %rcx

.Ltail:
	testq  %r8, %r8
	je     .Ldone
.Ltail_loop:
	movq   (%rsi), %rax
	# x = x - ((x >> 1) & 0x5555...)
	movq   %rax, %rdi
	shrq   $1, %rdi
	andq   %r9, %rdi
	subq   %rdi, %rax
	# x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
	movq   %rax, %rdi
	shrq   $2, %rdi
	andq   %r10, %rdi
	andq   %r10, %rax
	addq   %rdi, %rax
	# x = (x + (x >> 4)) & 0x0f0f...
	movq   %rax, %rdi
	shrq   $4, %rdi
	addq   %rdi, %rax
	andq   %r11, %rax
	# sum bytes into the top byte
	imulq  %rcx, %rax
	shrq   $56, %rax
	movq   %rax, (%rdx)
	addq   $8, %rsi
	addq   $8, %rdx
	decq   %r8
	jnz    .Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size popcount, . - popcount

	.section .note.GNU-stack,"",@progbits
