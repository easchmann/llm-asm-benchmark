	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# r11 = n*8               (row stride in bytes / vector byte length)
# r12 = r11 & -32         (byte offset end of full 4-double groups)
# r10 = i (row index), rax = current A row pointer, rbx = j*8
# ymm0 = dot accumulator / broadcast tmp[i]; ymm1/ymm2 scratch

atax:
	pushq	%rbx
	pushq	%r12

	leaq	(,%rsi,8), %r11		# r11 = n*8
	movq	%r11, %r12
	andq	$-32, %r12		# r12 = 8*(n & ~3)

# ---------------- Phase 1: tmp = A * x ----------------
	xorq	%r10, %r10		# i = 0
	movq	%rdx, %rax		# rax = &A[0][0]
.Lp1_row:
	cmpq	%rdi, %r10
	jge	.Lp1_done

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	xorq	%rbx, %rbx		# j byte offset = 0
.Lp1_vec:
	cmpq	%r12, %rbx
	jge	.Lp1_vec_done
	vmovupd	(%rax,%rbx), %ymm1	# A[i][j..j+3]
	vmulpd	(%rcx,%rbx), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rbx
	jmp	.Lp1_vec
.Lp1_vec_done:
	# horizontal sum of ymm0 -> low double of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lane0+lane2, lane1+lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_tail:				# n % 4 remaining elements
	cmpq	%r11, %rbx
	jge	.Lp1_tail_done
	vmovsd	(%rax,%rbx), %xmm1
	vmulsd	(%rcx,%rbx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rbx
	jmp	.Lp1_tail
.Lp1_tail_done:
	vmovsd	%xmm0, (%r9,%r10,8)	# tmp[i] = dot
	addq	%r11, %rax		# next row of A
	addq	$1, %r10
	jmp	.Lp1_row
.Lp1_done:

# ---------------- Phase 2: y = A^T * tmp ----------------
	# Initialize y from row 0 (m >= 1): y[j] = tmp[0] * A[0][j]
	movq	%rdx, %rax
	xorq	%rbx, %rbx
	vbroadcastsd	(%r9), %ymm0	# tmp[0]
.Lp2i_vec:
	cmpq	%r12, %rbx
	jge	.Lp2i_vec_done
	vmovupd	(%rax,%rbx), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rbx)	# write, not read-modify-write
	addq	$32, %rbx
	jmp	.Lp2i_vec
.Lp2i_vec_done:
.Lp2i_tail:
	cmpq	%r11, %rbx
	jge	.Lp2i_tail_done
	vmovsd	(%rax,%rbx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rbx)
	addq	$8, %rbx
	jmp	.Lp2i_tail
.Lp2i_tail_done:

	# Accumulate rows 1..m-1: y[j] += tmp[i] * A[i][j]
	movq	$1, %r10
	addq	%r11, %rax		# rax = &A[1][0]
.Lp2_row:
	cmpq	%rdi, %r10
	jge	.Lp2_done
	vbroadcastsd	(%r9,%r10,8), %ymm0	# tmp[i]
	xorq	%rbx, %rbx
.Lp2_vec:
	cmpq	%r12, %rbx
	jge	.Lp2_vec_done
	vmovupd	(%r8,%rbx), %ymm1	# y[j..j+3]
	vmovupd	(%rax,%rbx), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rbx)
	addq	$32, %rbx
	jmp	.Lp2_vec
.Lp2_vec_done:
.Lp2_tail:
	cmpq	%r11, %rbx
	jge	.Lp2_tail_done
	vmovsd	(%rax,%rbx), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	# tmp[i] * A[i][j]
	vaddsd	(%r8,%rbx), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rbx)
	addq	$8, %rbx
	jmp	.Lp2_tail
.Lp2_tail_done:
	addq	%r11, %rax
	addq	$1, %r10
	jmp	.Lp2_row
.Lp2_done:

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
