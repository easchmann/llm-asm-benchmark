	.text
	.globl syrk
	.type syrk, @function

syrk:
	pushq	%rbx

	# rbx = m & ~3
	movq	%rsi, %rbx
	andl	$-4, %ebx

	# Save bases and bounds
	movq	%rdx, %r12     # C base
	movq	%rcx, %r13     # A base
	movq	%rdi, %r14     # n
	movq	%rsi, %r15     # m

	# Strides in bytes
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r9      # m * 8

	movq	%rdi, %rax
	shlq	$3, %rax
	movq	%rax, %r10     # n * 8

	# i = 0
	movq	$0, %r8

.Lrow_loop:
	cmpq	%r14, %r8
	jge	.Ldone

	# &A[i][0]
	movq	%r13, %r11
	imulq	%r8, %r9
	addq	%r9, %r11

	# &C[i][0]
	movq	%r12, %rax
	imulq	%r8, %r10
	addq	%r10, %rax

	# j from 0 to i
	movq	$0, %rcx

.Lcol_loop:
	cmpq	%r8, %rcx
	jg	.Lnext_row

	# &A[j][0]
	movq	%r13, %rdx
	imulq	%rcx, %r9
	addq	%r9, %rdx

	# Dot product: sum_k A[i][k] * A[j][k]
	vxorps	%ymm2, %ymm2, %ymm2
	movq	$0, %rax

.Lvec_loop:
	cmpq	%rbx, %rax
	jge	.Lscalar_part

	# Address: r11 + rax*8 and rdx + rax*8
	# Use scale index: (r11, rax, 8) doesn't work because rax is 64-bit and we need to multiply by 8
	# Actually (r11, rax, 8) means r11 + rax*8 which is what we want!
	
	vmovupd	(%r11, %rax, 8), %ymm3
	vmovupd	(%rdx, %rax, 8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Lvec_loop

.Lscalar_part:
.Lscalar_tail:
	cmpq	%r15, %rax
	jge	.Lreduce

	vmovsd	(%r11, %rax, 8), %xmm4
	vmovsd	(%rdx, %rax, 8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	addq	$1, %rax
	jmp	.Lscalar_tail

.Lreduce:
	# Reduce ymm2 to scalar
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2
	# xmm2 = [x0+x2, x1+x3]
	vpermilpd	$0x55, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	# xmm2[0] = total sum

	# C[i][j] = beta * C[i][j] + alpha * dot
	# C[i][j] is at rax + rcx*8
	vmovsd	(%rax, %rcx, 8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm0, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax, %rcx, 8)

	# j++
	addq	$1, %rcx
	jmp	.Lcol_loop

.Lnext_row:
	addq	$1, %r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size syrk, .-syrk
