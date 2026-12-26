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
	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp
	# xmm0=alpha, xmm1=beta

	# ---------------- Phase 1: tmp = alpha * A * B ----------------
	movq	%r8, %r13		# &tmp[i][0]
	movq	%r9, %r14		# &A[i][0]
	movq	%rsi, %r9
	andq	$-4, %r9		# nj & -4
	xorl	%ebx, %ebx		# i = 0

.Lp1_i:
	# zero tmp[i][0..nj)
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax		# j = 0
.Lp1_zv:
	cmpq	%r9, %rax
	jae	.Lp1_zs
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%rsi, %rax
	jae	.Lp1_kinit
	movq	$0, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_zs

.Lp1_kinit:
	movq	%r10, %r15		# &B[k][0]
	xorl	%ebp, %ebp		# k = 0
.Lp1_k:
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd %xmm2, %ymm2
	xorl	%eax, %eax		# j = 0
.Lp1_jv:
	cmpq	%r9, %rax
	jae	.Lp1_js
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	(%r13,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%rsi, %rax
	jae	.Lp1_knext
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_js
.Lp1_knext:
	leaq	(%r15,%rsi,8), %r15	# next row of B
	addq	$1, %rbp
	cmpq	%rdx, %rbp
	jb	.Lp1_k
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rdx,8), %r14	# next row of A
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jb	.Lp1_i

	# ---------------- Phase 2: D = beta * D + tmp * C ----------------
	vbroadcastsd %xmm1, %ymm3	# beta in all lanes
	movq	%rcx, %r9
	andq	$-4, %r9		# nl & -4
	movq	%r8, %r13		# &tmp[i][0]
	movq	%r12, %r14		# &D[i][0]
	xorl	%ebx, %ebx		# i = 0

.Lp2_i:
	# D[i][0..nl) *= beta
	xorl	%eax, %eax		# l = 0
.Lp2_sv:
	cmpq	%r9, %rax
	jae	.Lp2_ss
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_sv
.Lp2_ss:
	cmpq	%rcx, %rax
	jae	.Lp2_jinit
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm1, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_ss

.Lp2_jinit:
	movq	%r11, %r15		# &C[j][0]
	xorl	%ebp, %ebp		# j = 0
.Lp2_j:
	vbroadcastsd (%r13,%rbp,8), %ymm2	# tmp[i][j]
	xorl	%eax, %eax		# l = 0
.Lp2_lv:
	cmpq	%r9, %rax
	jae	.Lp2_ls
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmpq	%rcx, %rax
	jae	.Lp2_jnext
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_ls
.Lp2_jnext:
	leaq	(%r15,%rcx,8), %r15	# next row of C
	addq	$1, %rbp
	cmpq	%rsi, %rbp
	jb	.Lp2_j
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rcx,8), %r14	# next row of D
	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jb	.Lp2_i

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
