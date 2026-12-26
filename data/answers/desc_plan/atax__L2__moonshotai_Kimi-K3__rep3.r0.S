# atax: y = A^T (A x)
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%r12

	movq	%rsi, %rbx
	shlq	$3, %rbx		# rbx = 8*n (row stride in bytes)
	movq	%rsi, %r12
	andq	$-4, %r12		# r12 = n & ~3 (vector-loop element bound)

# -------------------------------------------------------------------------
# Phase 1: tmp[i] = dot(A[i,:], x)   for i = 0 .. m-1
# -------------------------------------------------------------------------
	xorq	%r10, %r10		# r10 = i = 0
	movq	%rdx, %r11		# r11 = &A[i*n]
.Lp1_outer:
	cmpq	%rdi, %r10
	jge	.Lp1_done

	vxorpd	%ymm0, %ymm0, %ymm0	# dot accumulator
	xorq	%rax, %rax		# rax = j = 0

.Lp1_vec:				# 4 doubles per iteration
	cmpq	%r12, %rax
	jge	.Lp1_vec_done
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lp1_vec
.Lp1_vec_done:

	# horizontal sum of ymm0 into low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lp1_tail:				# remaining n mod 4 elements
	cmpq	%rsi, %rax
	jge	.Lp1_tail_done
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lp1_tail
.Lp1_tail_done:

	vmovsd	%xmm0, (%r9,%r10,8)	# tmp[i] = result
	addq	%rbx, %r11		# advance to next row of A
	incq	%r10
	jmp	.Lp1_outer
.Lp1_done:

# -------------------------------------------------------------------------
# Phase 2, row 0 (store pass): y[j] = A[0,j] * tmp[0]
# -------------------------------------------------------------------------
	vbroadcastsd	(%r9), %ymm3	# ymm3 = tmp[0] in all lanes
	movq	%rdx, %r11		# r11 = &A[0]
	xorq	%rax, %rax		# j = 0

.Lp2s_vec:
	cmpq	%r12, %rax
	jge	.Lp2s_vec_done
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lp2s_vec
.Lp2s_vec_done:

.Lp2s_tail:
	cmpq	%rsi, %rax
	jge	.Lp2s_tail_done
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	incq	%rax
	jmp	.Lp2s_tail
.Lp2s_tail_done:

	addq	%rbx, %r11		# r11 = &A[n] (row 1)
	movq	$1, %r10		# i = 1

# -------------------------------------------------------------------------
# Phase 2, rows 1..m-1 (accumulate): y[j] += A[i,j] * tmp[i]
# -------------------------------------------------------------------------
.Lp2_outer:
	cmpq	%rdi, %r10
	jge	.Lp2_done

	vbroadcastsd	(%r9,%r10,8), %ymm3	# ymm3 = tmp[i] in all lanes
	xorq	%rax, %rax			# j = 0

.Lp2_vec:
	cmpq	%r12, %rax
	jge	.Lp2_vec_done
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r8,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_vec_done:

.Lp2_tail:
	cmpq	%rsi, %rax
	jge	.Lp2_tail_done
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r8,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax,8)
	incq	%rax
	jmp	.Lp2_tail
.Lp2_tail_done:

	addq	%rbx, %r11		# advance to next row of A
	incq	%r10
	jmp	.Lp2_outer
.Lp2_done:

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax

	.section .note.GNU-stack,"",@progbits
