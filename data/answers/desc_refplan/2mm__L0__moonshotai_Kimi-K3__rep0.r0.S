	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	# System V: ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9,
	#           alpha=xmm0, beta=xmm1; B, C, D passed on the stack.
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# r10 = B
	movq	64(%rsp), %r11		# r11 = C
	movq	72(%rsp), %r12		# r12 = D

	# ----------------------------------------------------------------
	# Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
	# ----------------------------------------------------------------
	movq	%r9, %r14		# r14 -> row i of A
	movq	%rsi, %r9
	andq	$-4, %r9		# r9 = nj & -4 (rows of length >= 4 handled by AVX)
	movq	%r8, %r13		# r13 -> row i of tmp
	xorl	%ebx, %ebx		# rbx = i = 0

.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done

	# zero tmp row (tmp contents are undefined)
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax		# rax = j = 0
.Lp1_zv:
	cmpq	%r9, %rax
	jge	.Lp1_zs
	vmovups	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%rsi, %rax
	jge	.Lp1_zdone
	vmovsd	%xmm4, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_zs
.Lp1_zdone:

	xorl	%ebp, %ebp		# rbp = k = 0
	movq	%r10, %r15		# r15 -> row k of B
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_kdone

	vmulsd	(%r14,%rbp,8), %xmm0, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd %xmm2, %ymm2		# broadcast s (low lane still s)

	xorl	%eax, %eax		# rax = j = 0
.Lp1_jv:
	cmpq	%r9, %rax
	jge	.Lp1_js
	vmovups	(%r13,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4	# tmp[i][j..j+3] += s * B[k][j..j+3]
	vmovups	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%rsi, %rax
	jge	.Lp1_jdone
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%r15,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# tmp[i][j] += s * B[k][j]
	vmovsd	%xmm4, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_js
.Lp1_jdone:

	leaq	(%r15,%rsi,8), %r15	# r15 += nj (next row of B)
	addq	$1, %rbp
	jmp	.Lp1_k
.Lp1_kdone:

	leaq	(%r13,%rsi,8), %r13	# r13 += nj (next row of tmp)
	leaq	(%r14,%rdx,8), %r14	# r14 += nk (next row of A)
	addq	$1, %rbx
	jmp	.Lp1_i
.Lp1_done:

	# ----------------------------------------------------------------
	# Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
	# ----------------------------------------------------------------
	vbroadcastsd %xmm1, %ymm3	# ymm3 = beta broadcast (xmm1 stays scalar beta)
	movq	%r8, %r13		# r13 -> row i of tmp
	movq	%r12, %r14		# r14 -> row i of D
	movq	%rcx, %r9
	andq	$-4, %r9		# r9 = nl & -4
	xorl	%ebx, %ebx		# rbx = i = 0

.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done

	# scale D row by beta
	xorl	%eax, %eax		# rax = l = 0
.Lp2_sv:
	cmpq	%r9, %rax
	jge	.Lp2_ss
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4	# D[i][l..l+3] *= beta
	vmovups	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_sv
.Lp2_ss:
	cmpq	%rcx, %rax
	jge	.Lp2_sdone
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4	# D[i][l] *= beta
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_ss
.Lp2_sdone:

	xorl	%ebp, %ebp		# rbp = j = 0
	movq	%r11, %r15		# r15 -> row j of C
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_jdone

	vbroadcastsd (%r13,%rbp,8), %ymm2	# broadcast tmp[i][j]

	xorl	%eax, %eax		# rax = l = 0
.Lp2_lv:
	cmpq	%r9, %rax
	jge	.Lp2_ls
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4	# D[i][l..l+3] += tmp[i][j] * C[j][l..l+3]
	vmovups	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmpq	%rcx, %rax
	jge	.Lp2_ldone
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	(%r15,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	# D[i][l] += tmp[i][j] * C[j][l]
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_ls
.Lp2_ldone:

	leaq	(%r15,%rcx,8), %r15	# r15 += nl (next row of C)
	addq	$1, %rbp
	jmp	.Lp2_j
.Lp2_jdone:

	leaq	(%r13,%rsi,8), %r13	# r13 += nj (next row of tmp)
	leaq	(%r14,%rcx,8), %r14	# r14 += nl (next row of D)
	addq	$1, %rbx
	jmp	.Lp2_i
.Lp2_done:

	# restore callee-saved registers and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
