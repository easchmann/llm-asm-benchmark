	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# R10 = row size in bytes (8*n).
	movq	%rdi, %r10
	salq	$3, %r10

	# R11 = byte length of the largest complete four-double prefix.
	movq	%r10, %r11
	andq	$-32, %r11

	.p2align 4
.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2       # A dot-product accumulators
	vxorpd	%ymm3, %ymm3, %ymm3       # B dot-product accumulators
	xorl	%eax, %eax                # within-row byte offset

	cmpq	%r11, %rax
	jae	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi,%rax), %ymm4
	vmovupd	(%r8,%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	(%rdx,%rax), %ymm4
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$32, %rax
	cmpq	%r11, %rax
	jb	.Lvector_loop

.Lreduce:
	# Reduce the four A lanes to XMM2[63:0].
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the four B lanes to XMM3[63:0].
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	cmpq	%r10, %rax
	jae	.Lrow_done

	.p2align 4
.Lscalar_tail:
	vmovsd	(%rsi,%rax), %xmm4
	vmovsd	(%r8,%rax), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vmovsd	(%rdx,%rax), %xmm4
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	addq	$8, %rax
	cmpq	%r10, %rax
	jb	.Lscalar_tail

.Lrow_done:
	vmovsd	%xmm2, (%rcx)              # tmp[i] = A row dot x

	vmulsd	%xmm2, %xmm0, %xmm4        # alpha * tmp[i]
	vmulsd	%xmm3, %xmm1, %xmm5        # beta * (B row dot x)
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9)

	addq	%r10, %rsi                 # next A row
	addq	%r10, %rdx                 # next B row
	addq	$8, %rcx
	addq	$8, %r9

	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
