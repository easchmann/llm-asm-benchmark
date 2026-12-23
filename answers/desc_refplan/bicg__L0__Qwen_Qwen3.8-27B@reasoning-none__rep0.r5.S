	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Entry:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# r at 8(%rsp)

	movq	8(%rsp), %r10        # r10 = r pointer

	pushq	%r14
	pushq	%r15
	pushq	%rbx

	movq	%rdi, %r11           # r11 = m
	movq	%rsi, %r12           # r12 = n
	movq	%rcx, %r13           # r13 = s
	# rdx = A, r8 = q, r9 = p, r10 = r

	# Step 1: Clear s[0..m-1] = 0.0
	movq	%r13, %rax
	movq	%r11, %rcx
	shrq	%rcx, 2
	jz	.Lclear_tail

.Lclear_vec:
	vmovdqu	.LLC_zero(%rip), %ymm0
	vmovdqu	%ymm0, (%rax)
	addq	$32, %rax
	dec	%rcx
	jnz	.Lclear_vec

.Lclear_tail:
	movq	%r11, %rcx
	andq	$3, %rcx
	jz	.Lclear_done

.Lclear_tail_loop:
	movdqu	.LLC_zero(%rip), %xmm0
	movdqu	%xmm0, (%rax)
	addq	$8, %rax
	dec	%rcx
	jnz	.Lclear_tail_loop

.Lclear_done:
	# Main loop
	movq	%r12, %r14           # r14 = remaining rows
	jz	.Lfinish

.Lrow_loop:
	vbroadcastsd	(%r10), %ymm3
	addq	$8, %r10

	vxorpd	%ymm2, %ymm2, %ymm2

	movq	%r11, %rcx
	andq	$-4, %rcx

	movq	%rdx, %r15
	movq	%r9, %rax
	movq	%r13, %rbx

.Lrow_vec:
	jz	.Lrow_scalar_start

	vmovdqu	(%r15), %ymm0
	vmovdqu	(%rax), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm4
	vaddpd	%ymm2, %ymm4, %ymm2

	vmulpd	%ymm3, %ymm0, %ymm4
	vmovdqu	(%rbx), %ymm1
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovdqu	%ymm1, (%rbx)

	addq	$32, %r15
	addq	$32, %rax
	addq	$32, %rbx
	subq	$4, %rcx
	jnz	.Lrow_vec

.Lrow_scalar_start:
	movq	%r11, %rcx
	andq	$3, %rcx
	jz	.Lrow_end

.Lrow_scalar_loop:
	movsd	(%r15), %xmm0
	movsd	(%rax), %xmm1
	vmulpd	%xmm1, %xmm0, %xmm4
	vaddpd	%xmm2, %xmm4, %xmm2

	vmulpd	%xmm3, %xmm0, %xmm4
	movsd	(%rbx), %xmm1
	vaddpd	%xmm4, %xmm1, %xmm1
	movsd	%xmm1, (%rbx)

	addq	$8, %r15
	addq	$8, %rax
	addq	$8, %rbx
	dec	%rcx
	jnz	.Lrow_scalar_loop

.Lrow_end:
	vextractf128	$1, %ymm2, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	movsd	%xmm2, (%r8)
	addq	$8, %r8

	movq	%r11, %rax
	salq	$3, %rax
	addq	%rax, %rdx

	dec	%r14
	jnz	.Lrow_loop

.Lfinish:
	vzeroupper
	popq	%rbx
	popq	%r15
	popq	%r14
	ret

	.data
	.align 32
.LLC_zero:
	.zero	32

	.size bicg, . - bicg
