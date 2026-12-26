	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# r10 = B
	movq	64(%rsp), %r11		# r11 = C
	movq	72(%rsp), %r12		# r12 = D

	# ---------------- Phase 1: tmp = alpha * A * B ----------------
	movq	%r9, %r14		# r14 = row pointer into A
	movq	%rsi, %r9
	andq	$-4, %r9		# r9 = nj & -4
	movq	%r8, %r13		# r13 = row pointer into tmp
	xorl	%ebx, %ebx		# i = 0
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done

	# zero tmp row i (tmp contents are undefined)
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax		# j = 0
.Lp1_zv:
	cmpq	%r9, %rax
	jge	.Lp1_zs
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%rsi, %rax
	jge	.Lp1_zdone
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_zs
.Lp1_zdone:

	xorl	%ebp, %ebp		# k = 0
	movq	%r10, %r15		# r15 = row pointer into B
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_kdone
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd %xmm2, %ymm2
	xorl	%eax, %eax		# j = 0
.Lp1_v:
	cmpq	%r9, %rax
	jge	.Lp1_s
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r13,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_v
.Lp1_s:
	cmpq	%rsi, %rax
	jge	.Lp1_sdone
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_s
.Lp1_sdone:
	leaq	(%r15,%rsi,8), %r15	# B row += nj
	incq	%rbp
	jmp	.Lp1_k
.Lp1_kdone:
	leaq	(%r13,%rsi,8), %r13	# tmp row += nj
	leaq	(%r14,%rdx,8), %r14	# A row += nk
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

	# ---------------- Phase 2: D = beta*D + tmp*C ----------------
	vbroadcastsd %xmm1, %ymm3	# ymm3 = {beta,beta,beta,beta}
	movq	%rcx, %r9
	andq	$-4, %r9		# r9 = nl & -4
	movq	%r8, %r13		# tmp row pointer
	movq	%r12, %r14		# D row pointer
	xorl	%ebx, %ebx		# i = 0
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done

	# scale D row i by beta
	xorl	%eax, %eax		# l = 0
.Lp2_cv:
	cmpq	%r9, %rax
	jge	.Lp2_cs
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_cv
.Lp2_cs:
	cmpq	%rcx, %rax
	jge	.Lp2_cdone
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_cs
.Lp2_cdone:

	xorl	%ebp, %ebp		# j = 0
	movq	%r11, %r15		# r15 = row pointer into C
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_jdone
	vmovsd	(%r13,%rbp,8), %xmm2
	vbroadcastsd %xmm2, %ymm2	# tmp[i][j]
	xorl	%eax, %eax		# l = 0
.Lp2_v:
	cmpq	%r9, %rax
	jge	.Lp2_s
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r14,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_v
.Lp2_s:
	cmpq	%rcx, %rax
	jge	.Lp2_sdone
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r14,%rax,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_s
.Lp2_sdone:
	leaq	(%r15,%rcx,8), %r15	# C row += nl
	incq	%rbp
	jmp	.Lp2_j
.Lp2_jdone:
	leaq	(%r13,%rsi,8), %r13	# tmp row += nj
	leaq	(%r14,%rcx,8), %r14	# D row += nl
	incq	%rbx
	jmp	.Lp2_i
.Lp2_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
