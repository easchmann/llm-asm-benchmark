	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %r8
	andq	$-4, %r8
	je	.scalar_start

	vpxor	%xmm1, %xmm1, %xmm1

.loop_vector:
	vmovdqu	(%rsi), %ymm0

	vpsrld	$1, %ymm0, %ymm2
	vpand	ymm_55555555(%rip), %ymm2, %ymm2
	vpand	ymm_55555555(%rip), %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsrld	$2, %ymm0, %ymm2
	vpand	ymm_33333333(%rip), %ymm2, %ymm2
	vpand	ymm_33333333(%rip), %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsrld	$4, %ymm0, %ymm2
	vpand	ymm_0F0F0F0F(%rip), %ymm2, %ymm2
	vpand	ymm_0F0F0F0F(%rip), %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsadbw	%ymm1, %ymm0, %ymm2

	vmovdqu	%ymm2, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %r8
	jg	.loop_vector

	movq	%rdi, %r8
	andq	$3, %r8

.scalar_start:
	testq	%r8, %r8
	jle	.done

.scalar_loop:
	movq	(%rsi), %rax
	movabsq	$0x5555555555555555, %r9
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	movabsq	$0x3333333333333333, %r9
	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	movabsq	$0x0F0F0F0F0F0F0F0F, %r9
	movq	%rax, %rcx
	shrq	$4, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$32, %rcx
	addq	%rcx, %rax
	andq	$0xFFFFFFFF, %rax
	movq	%rax, %rcx
	shrq	$16, %rcx
	addq	%rcx, %rax
	andq	$0xFFFF, %rax
	movq	%rax, %rcx
	shrq	$8, %rcx
	addq	%rcx, %rax
	andq	$0xFF, %rax

	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %r8
	jg	.scalar_loop

.done:
	vzeroupper
	ret

	.section .rodata
	.balign 32
ymm_55555555:
	.quad	0x5555555555555555, 0x5555555555555555
	.quad	0x5555555555555555, 0x5555555555555555
ymm_33333333:
	.quad	0x3333333333333333, 0x3333333333333333
	.quad	0x3333333333333333, 0x3333333333333333
ymm_0F0F0F0F:
	.quad	0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

	.section .note.GNU-stack,"",@progbits
