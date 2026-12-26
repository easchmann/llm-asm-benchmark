# mm2: D = beta*D + alpha*(A*B)*C
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV AMD64 args:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#   r8=tmp  r9=A    B=[rsp+8]  C=[rsp+16]  D=[rsp+24]  (at entry)
# After 6 callee-saved pushes the stack args sit at +56/+64/+72.

	.text
	.p2align 4
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm14		# alpha in all 4 lanes
	vbroadcastsd	%xmm1, %ymm15		# beta  in all 4 lanes
	vxorpd	%ymm3, %ymm3, %ymm3		# zero register (clearing tmp)

# ---------------------------------------------------------------------------
# Pass 1: tmp = alpha * (A x B), ikj order, unit-stride inner loop over j.
#   r12 = B base        r13 = nj*8         r14 = (nj*8) & -32
#   rbx = B row ptr     r9  = A row ptr    r15 = tmp row ptr
#   r10 = i             r11 = k            rax = byte offset in row
# ---------------------------------------------------------------------------
	movq	56(%rsp), %r12			# B
	leaq	(,%rsi,8), %r13			# nj_bytes
	movq	%r13, %r14
	andq	$-32, %r14			# nj_vec_bytes
	movq	%r8, %r15			# tmp row ptr = tmp
						# r9 already = A row ptr
	xorq	%r10, %r10			# i = 0
.Lp1_i:
	# -- zero tmp[i][0..nj) --
	xorq	%rax, %rax
.Lp1_zv:
	cmpq	%r14, %rax			# vector part: 4 doubles/iter
	jae	.Lp1_zs
	vmovupd	%ymm3, (%r15,%rax)
	addq	$32, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%r13, %rax			# scalar tail
	jae	.Lp1_zd
	vmovsd	%xmm3, (%r15,%rax)
	addq	$8, %rax
	jmp	.Lp1_zs
.Lp1_zd:
	# -- k loop: tmp[i][:] += (alpha*A[i][k]) * B[k][:] --
	movq	%r12, %rbx			# restart B rows
	xorq	%r11, %r11			# k = 0
.Lp1_k:
	cmpq	%rdx, %r11			# k < nk ?
	jae	.Lp1_kd
	vbroadcastsd	(%r9,%r11,8), %ymm2	# a = A[i][k]
	vmulpd	%ymm14, %ymm2, %ymm2		# a *= alpha (all lanes)
	xorq	%rax, %rax
.Lp1_jv:
	cmpq	%r14, %rax
	jae	.Lp1_js
	vmovupd	(%rbx,%rax), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%r15,%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%r15,%rax)
	addq	$32, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%r13, %rax
	jae	.Lp1_jd
	vmovsd	(%rbx,%rax), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%r15,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	jmp	.Lp1_js
.Lp1_jd:
	leaq	(%rbx,%rsi,8), %rbx		# next B row (+= nj*8)
	incq	%r11
	jmp	.Lp1_k
.Lp1_kd:
	leaq	(%r9,%rdx,8), %r9		# next A row   (+= nk*8)
	leaq	(%r15,%rsi,8), %r15		# next tmp row (+= nj*8)
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lp1_i

# ---------------------------------------------------------------------------
# Pass 2: D = beta*D + tmp x C, ikj order (k index here is j), inner loop l.
#   r13 = C base        r14 = D base       r12 = nl*8
#   rdx = (nl*8) & -32  rbx = D row ptr    rbp = C row ptr
#   r15 = tmp row ptr   r10 = i            r11 = j
#   rax = byte offset in row
# ---------------------------------------------------------------------------
	movq	64(%rsp), %r13			# C
	movq	72(%rsp), %r14			# D
	leaq	(,%rcx,8), %r12			# nl_bytes
	movq	%r12, %rdx
	andq	$-32, %rdx			# nl_vec_bytes (nk is dead)
	movq	%r8, %r15			# tmp row ptr = tmp
	movq	%r14, %rbx			# D row ptr = D
	xorq	%r10, %r10			# i = 0
.Lp2_i:
	# -- D[i][0..nl) *= beta --
	xorq	%rax, %rax
.Lp2_sv:
	cmpq	%rdx, %rax
	jae	.Lp2_ss
	vmovupd	(%rbx,%rax), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rax)
	addq	$32, %rax
	jmp	.Lp2_sv
.Lp2_ss:
	cmpq	%r12, %rax
	jae	.Lp2_sd
	vmovsd	(%rbx,%rax), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	jmp	.Lp2_ss
.Lp2_sd:
	# -- j loop: D[i][:] += tmp[i][j] * C[j][:] --
	movq	%r13, %rbp			# restart C rows
	xorq	%r11, %r11			# j = 0
.Lp2_j:
	cmpq	%rsi, %r11			# j < nj ?
	jae	.Lp2_jd
	vbroadcastsd	(%r15,%r11,8), %ymm2	# t = tmp[i][j]
	xorq	%rax, %rax
.Lp2_lv:
	cmpq	%rdx, %rax
	jae	.Lp2_ls
	vmovupd	(%rbp,%rax), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	(%rbx,%rax), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx,%rax)
	addq	$32, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmpq	%r12, %rax
	jae	.Lp2_ld
	vmovsd	(%rbp,%rax), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	(%rbx,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	jmp	.Lp2_ls
.Lp2_ld:
	leaq	(%rbp,%rcx,8), %rbp		# next C row (+= nl*8)
	incq	%r11
	jmp	.Lp2_j
.Lp2_jd:
	leaq	(%r15,%rsi,8), %r15		# next tmp row (+= nj*8)
	leaq	(%rbx,%rcx,8), %rbx		# next D row   (+= nl*8)
	incq	%r10
	cmpq	%rdi, %r10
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

	.section .note.GNU-stack,"",@progbits
