	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movq	%rdi, %r8
	andq	$-4, %r8
	je	.scalar_start

	vpxor	%xmm1, %xmm1, %xmm1

	movabsq	$0x5555555555555555, %r10
	movabsq	$0x3333333333333333, %r11
	movabsq	$0x0F0F0F0F0F0F0F0F, %rcx

	vmovq	%r10, %xmm5
	vpbroadcastq	%xmm5, %ymm5
	vmovq	%r11, %xmm6
	vpbroadcastq	%xmm6, %ymm6
	vmovq	%rcx, %xmm7
	vpbroadcastq	%xmm7, %ymm7

.loop_vector:
	vmovdqu	(%rsi), %ymm0

	vpsrld	$1, %ymm0, %ymm2
	vpand	%ymm5, %ymm2, %ymm2
	vpand	%ymm5, %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsrld	$2, %ymm0, %ymm2
	vpand	%ymm6, %ymm2, %ymm2
	vpand	%ymm6, %ymm0, %ymm3
	vpaddb	%ymm3, %ymm2, %ymm0

	vpsrld	$4, %ymm0, %ymm2
	vpand	%ymm7, %ymm2, %ymm2
	vpand	%ymm7, %ymm0, %ymm3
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

	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0F0F0F0F0F0F0F0F, %r11

.scalar_loop:
	movq	(%rsi), %rax
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r9, %rcx
	andq	%r9, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$2, %rcx
	andq	%r10, %rcx
	andq	%r10, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$4, %rcx
	andq	%r11, %rcx
	andq	%r11, %rax
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$32, %rcx
	addq	%rcx, %rax
	movabsq	$0xFFFFFFFF, %r8
	andq	%r8, %rax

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
	subq	$1, %rdi_cnt_placeholder

.finished:
	vzeroupper
	ret

	.section .note.GNU-stack,"",@progbits
