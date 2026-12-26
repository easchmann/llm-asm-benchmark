	.file	"bicg.s"

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# System V arguments:
	#   m -> rdi, n -> rsi, A -> rdx, s -> rcx, q -> r8, p -> r9, r -> 8(%rsp)
	# Only caller-saved registers are used, nothing is pushed, so %rsp stays
	# put and the stack argument remains reachable at 8(%rsp).
	movq	8(%rsp), %r10			# r pointer (advances)

	# ----------------- s[j] = 0.0 for j in [0, m) -----------------
	movq	%rdi, %r11
	andq	$-4, %r11			# vector limit: m & ~3
	xorl	%eax, %eax			# j = 0
	vxorpd	%xmm0, %xmm0, %xmm0

1:						# vector part: 4 doubles
	cmpq	%r11, %rax
	jge	2f
	vxorpd	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	1b

2:						# scalar tail
	cmpq	%rdi, %rax
	jge	3f
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	2b

3:
	# ----------------- loop over the n rows -----------------
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2		# q accumulator for this row
	vbroadcastsd	(%r10), %ymm3		# ymm3 = r[i] broadcast
	xorl	%eax, %eax			# j = 0
	movq	%rdi, %r11
	andq	$-4, %r11			# vector limit: m & ~3

.Lvec:						# j..j+3 vector body
	cmpq	%r11, %rax
	jge	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm0		# A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm4	# A * p[j..j+3]
	vaddpd	%ymm4, %ymm2, %ymm2		# accumulate dot product
	vmulpd	%ymm3, %ymm0, %ymm5		# r[i] * A
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5	# s[j..j+3] += ...
	vmovupd	%ymm5, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lvec

.Lreduce:					# horizontal sum of ymm2
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2		# xmm2 = full dot product

.Lscal:						# scalar tail of the row
	cmpq	%rdi, %rax
	jge	.Lrowend
	vmovsd	(%rdx,%rax,8), %xmm0		# A[i][j]
	vmulsd	(%r9,%rax,8), %xmm0, %xmm4	# * p[j]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm3, %xmm0, %xmm5		# r[i] * A[i][j]
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5	# s[j] += ...
	vmovsd	%xmm5, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lscal

.Lrowend:
	vmovsd	%xmm2, (%r8)			# q[i] = row dot p
	addq	$8, %r8				# next q element
	addq	$8, %r10			# next r element
	leaq	(%rdx,%rdi,8), %rdx		# next row of A (+ 8*m bytes)
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
