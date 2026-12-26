	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r15
	subq	$32, %rsp

	# Arguments: %rdi=n, %rsi=sorted, %rdx=q, %rcx=keys, %r8=idx
	movq	%rsi, %r12
	movq	%rdx, %r15

	# Constants on stack
	movq	$1, (%rsp)
	movq	%rdi, 8(%rsp)

	# Pointers
	movq	%r8, %rdx

	# Pre-load SIMD constants
	vpbroadcastq 8(%rsp), %ymm7       # ymm7 = n
	vpbroadcastq (%rsp), %ymm14       # ymm14 = 1
	vpcmpeqq %ymm7, %ymm7, %ymm15    # ymm15 = all ones

	# SIMD group count
	movq	%r15, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %rbx

	testq	%rbx, %rbx
	jz	.Lscalar_start

.Lgroup_loop:
	vmovdqu	(%rcx), %ymm0
	addq	$32, %rcx

	vpxor	%ymm1, %ymm1, %ymm1       # lo = 0
	vpbroadcastq 8(%rsp), %ymm2      # hi = n

.Lbs_iter:
	# mid = lo + ((hi - lo) >> 1)  [overflow-safe]
	vpsubq	%ymm1, %ymm2, %ymm3
	vpsrlq	$1, %ymm3, %ymm3
	vpaddq	%ymm1, %ymm3, %ymm3

	# Check if all lanes done
	vpcmpeqq	%ymm2, %ymm1, %ymm4
	vpmovmskb	%ymm4, %eax
	cmp	$15, %eax
	je	.Lstore_group

	# byte offset = mid * 8
	vpsllq	$3, %ymm3, %ymm5
	vgatherqpd	%ymm5, (%r12, %ymm5, 1), %ymm6

	# ymm8 = (key > sorted[mid])
	vpcmpgtq	%ymm6, %ymm0, %ymm8

	# ymm9 = (sorted[mid] >= key) = go left
	vpxor	%ymm8, %ymm15, %ymm9
	# ymm10 = active = ~(hi == lo)
	vpxor	%ymm4, %ymm15, %ymm10

	# mid_plus_1
	vpaddq	%ymm3, %ymm14, %ymm14

	# mask_hi = go_left & active
	vpand	%ymm9, %ymm10, %ymm11

	# Update hi: hi = (hi & ~mask_hi) | (mid & mask_hi)
	vpxor	%ymm11, %ymm15, %ymm12
	vpand	%ymm12, %ymm2, %ymm12
	vpand	%ymm11, %ymm3, %ymm13
	vpor	%ymm13, %ymm12, %ymm2

	# mask_lo = ~go_left & active
	vpxor	%ymm9, %ymm15, %ymm13
	vpand	%ymm13, %ymm10, %ymm13

	# Update lo: lo = (lo & ~mask_lo) | ((mid+1) & mask_lo)
	vpxor	%ymm13, %ymm15, %ymm12
	vpand	%ymm12, %ymm1, %ymm12
	vpand	%ymm13, %ymm14, %ymm13
	vpor	%ymm13, %ymm12, %ymm1

	# Reload constant 1 for next iteration
	vpbroadcastq	(%rsp), %ymm14

	jmp	.Lbs_iter

.Lstore_group:
	vmovdqu	%ymm1, (%rdx)
	addq	$32, %rdx
	decq	%rbx
	jne	.Lgroup_loop

.Lscalar_start:
	movq	%r15, %rax
	andq	$3, %rax
	movq	%rax, %rbx

	testq	%rbx, %rbx
	jz	.Ldone

.Lscalar_key:
	movq	(%rcx), %r9
	addq	$8, %rcx
	xorq	%r10, %r10
	movq	%rdi, %r11

.Lscalar_bs:
	cmpq	%r11, %r10
	jge	.Lscalar_result
	movq	%r10, %rax
	addq	%r11, %rax
	shrq	$1, %rax
	cmpq	%r9, 0(%r12, %rax, 8)
	jge	.Lscalar_go_left
	leaq	1(%rax), %r10
	jmp	.Lscalar_bs
.Lscalar_go_left:
	movq	%rax, %r11
	jmp	.Lscalar_bs

.Lscalar_result:
	movq	%r10, (%rdx)
	addq	$8, %rdx
	decq	%rbx
	jne	.Lscalar_key

.Ldone:
	addq	$32, %rsp
	popq	%r15
	popq	%r12
	popq	%rbx
	ret

	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
