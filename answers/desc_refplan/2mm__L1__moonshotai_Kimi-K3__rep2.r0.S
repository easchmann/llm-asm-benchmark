	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# B
	movq	64(%rsp), %r11		# C
	movq	72(%rsp), %r12		# D

	/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
	movq	%r9, %r14		# r14 = &A[0][0]
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, %r9		# r9 = nj & -4  (A no longer needed via r9)
	movq	%r8, %r13		# r13 = &tmp[0][0]
	xorq	%rbx, %rbx		# i = 0
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done

	/* zero tmp[i][0..nj) */
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rax, %rax		# j = 0
.Lp1_zv:
	cmpq	%r9, %rax
	jge	.Lp1_zs
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%rsi, %rax
	jge	.Lp1_kinit
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_zs

.Lp1_kinit:
	xorq	%rbp, %rbp		# k = 0
	movq	%r10, %r15		# r15 = &B[0][0]
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_inext
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd %xmm2, %ymm2
	xorq	%rax, %rax		# j = 0
.Lp1_jv:
	cmpq	%r9, %rax
	jge	.Lp1_js
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%rsi, %rax
	jge	.Lp1_knext
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_js
.Lp1_knext:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	# next row of B
	jmp	.Lp1_k
.Lp1_inext:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rdx,8), %r14	# next row of A
	jmp	.Lp1_i
.Lp1_done:

	/* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, %r9		# r9 = nl & -4
	vbroadcastsd %xmm1, %ymm3	# beta broadcast
	xorq	%rbx, %rbx		# i = 0
	movq	%r8, %r13		# r13 = &tmp[0][0]
	movq	%r12, %r14		# r14 = &D[0][0]
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Ldone

	/* D[i][0..nl) *= beta */
	xorq	%rax, %rax		# l = 0
.Lp2_sv:
	cmpq	%r9, %rax
	jge	.Lp2_ss
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_sv
.Lp2_ss:
	cmpq	%rcx, %rax
	jge	.Lp2_jinit
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_ss

.Lp2_jinit:
	xorq	%rbp, %rbp		# j = 0
	movq	%r11, %r15		# r15 = &C[0][0]
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_inext
	vbroadcastsd (%r13,%rbp,8), %ymm2	# tmp[i][j]
	xorq	%rax, %rax		# l = 0
.Lp2_lv:
	cmpq	%r9, %rax
	jge	.Lp2_ls
	vmovupd	(%r14,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmpq	%rcx, %rax
	jge	.Lp2_jnext
	vmovsd	(%r14,%rax,8), %xmm4
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_ls
.Lp2_jnext:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	# next row of C
	jmp	.Lp2_j
.Lp2_inext:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rcx,8), %r14	# next row of D
	jmp	.Lp2_i

.Ldone:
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
