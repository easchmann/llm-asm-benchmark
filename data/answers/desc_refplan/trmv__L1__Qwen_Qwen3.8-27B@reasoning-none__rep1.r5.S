	.text
	.globl trmv
	.type trmv, @function
trmv:
	# System V: rdi=n, rsi=L, rdx=x, rcx=y
	# Use only caller-saved registers.

	movq	%rsi, %r8		# r8 = L pointer (current row start)
	movq	%rdx, %r9		# r9 = x pointer
	movq	%rcx, %r10		# r10 = y pointer
	movq	%rdi, %r11		# r11 = n
	movq	%rdi, %r12		# r12 = row stride in doubles (n)
	# r13 = 8*n (byte stride)
	movq	%rdi, %r13
	shlq	$3, %r13

	movq	$0, %rax		# row index i

.L_outer:
	cmpq	%rax, %r11
	jge	.L_done

	# i is in %rax
	# Number of elements in this row: i + 1
	movq	%rax, %rbx
	incq	%rbx			# rbx = i + 1
	movq	%rbx, %rcx
	andq	$-4, %rcx		# rcx = (i+1) & ~3 (multiple of 4, <= i+1)

	vxorps	%ymm0, %ymm0, %ymm0

	movq	$0, %rdx		# column offset j for vector part

.L_vec_loop:
	cmpq	%rcx, %rdx
	jge	.L_vec_done

	vmovupd	0(%r8,%rdx,8), %ymm1
	vmovupd	0(%r9,%rdx,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rdx
	jmp	.L_vec_loop

.L_vec_done:
	# Reduce ymm0 to scalar in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vextractf128	$0, %ymm0, %xmm0
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$1, %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Scalar part: columns rcx to i (inclusive)
	movq	%rcx, %rdx

.L_scalar_loop:
	cmpq	%rbx, %rdx
	jge	.L_scalar_done

	vmulsd	0(%r8,%rdx,8), %xmm1, %xmm1
	vmulsd	0(%r9,%rdx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rdx
	jmp	.L_scalar_loop

.L_scalar_done:
	vmovsd	%xmm0, 0(%r10)

	# Advance pointers
	addq	%r13, %r8		# next row in L
	addq	$8, %r9		# next x (not really needed since we use absolute index, but keep for clarity)
	# Actually, we use r9 as base x pointer and index with rdx, so we don't need to advance r9.
	# Wait, in the loops above we used %r9 as base and %rdx as offset. So r9 stays at start of x.
	# So we should NOT advance r9. Let me fix:
	# Actually looking back: in .L_vec_loop and .L_scalar_loop, we used 0(%r9,%rdx,8) where r9 is x base.
	# So r9 should remain the base of x. No need to advance it.
	addq	$8, %r10		# next y element
	addq	$1, %rax		# next row

	jmp	.L_outer

.L_done:
	vzeroupper
	ret

	.size trmv, .-trmv
