	.text
	.p2align	4
	.globl	mm2
	.type	mm2, @function
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
# rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
# r8=tmp  r9=A    [rsp+8]=B  [rsp+16]=C  [rsp+24]=D  (at entry)
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# r10 = B
	movq	64(%rsp), %r11		# r11 = C
	movq	72(%rsp), %r12		# r12 = D

# ================= Phase 1: tmp = alpha * A * B =================
	movq	%r9, %r14		# r14 = &A[0][0]
	movq	%rsi, %r9
	andq	$-4, %r9		# r9 = nj & -4 (vector limit)

	movq	%r8, %r13		# r13 = &tmp[0][0]
	xorl	%ebx, %ebx		# i = 0
.Lp1_i:
	# --- zero tmp row i ---
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax		# j = 0
.Lp1_zv:
	cmpq	%r9, %rax
	jge	.Lp1_zs
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%rsi, %rax
	jge	.Lp1_zdone
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_zs
.Lp1_zdone:
	# --- for k in [0, nk): tmp[i][:] += alpha*A[i][k] * B[k][:] ---
	movq	%r10, %r15		# r15 = &B[0][0]
	xorl	%ebp, %ebp		# k = 0
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_kdone
	vmulsd	(%r14,%rbp,8), %xmm0, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax		# j = 0
.Lp1_jv:
	cmpq	%r9, %rax
	jge	.Lp1_js
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r13,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%rsi, %rax
	jge	.Lp1_jdone
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_js
.Lp1_jdone:
	leaq	(%r15,%rsi,8), %r15	# next row of B
	incq	%rbp
	jmp	.Lp1_k
.Lp1_kdone:
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rdx,8), %r14	# next row of A
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lp1_i

# ================= Phase 2: D = beta*D + tmp * C =================
	movq	%rcx, %r9
	andq	$-4, %r9		# r9 = nl & -4 (vector limit)
	vbroadcastsd	%xmm1, %ymm3	# ymm3 = beta broadcast

	movq	%r8, %r13		# r13 = &tmp[0][0]
	movq	%r12, %r14		# r14 = &D[0][0]
	xorl	%ebx, %ebx		# i = 0
.Lp2_i:
	# --- scale D row i by beta ---
	xorl	%eax, %eax		# l = 0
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
	jge	.Lp2_sdone
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_ss
.Lp2_sdone:
	# --- for j in [0, nj): D[i][:] += tmp[i][j] * C[j][:] ---
	movq	%r11, %r15		# r15 = &C[0][0]
	xorl	%ebp, %ebp		# j = 0
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_jdone
	vbroadcastsd	(%r13,%rbp,8), %ymm2	# tmp[i][j] broadcast
	xorl	%eax, %eax		# l = 0
.Lp2_lv:
	cmpq	%r9, %rax
	jge	.Lp2_ls
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmpq	%rcx, %rax
	jge	.Lp2_ldone
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_ls
.Lp2_ldone:
	leaq	(%r15,%rcx,8), %r15	# next row of C
	incq	%rbp
	jmp	.Lp2_j
.Lp2_jdone:
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rcx,8), %r14	# next row of D
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lp2_i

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
