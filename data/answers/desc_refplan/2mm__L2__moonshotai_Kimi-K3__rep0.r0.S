	.text
	.globl	mm2
	.type	mm2, @function

## void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
##          double *tmp, const double *A, const double *B,
##          const double *C, double *D)
##
## rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, xmm0=alpha, xmm1=beta
## B, C, D passed on the stack.

mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# B
	movq	64(%rsp), %r11		# C
	movq	72(%rsp), %r12		# D

# ----------------------------------------------------------------------
# Phase 1: tmp = alpha * A * B
#   rbx = i, r13 = &tmp[i][0], r14 = &A[i][0]
#   rbp = k, r15 = &B[k][0]
#   rax = j, r9 = nj & -4
# ----------------------------------------------------------------------
	movq	%r9, %r14		# r14 = A (row 0)
	movq	%rsi, %r9
	andq	$-4, %r9		# r9 = nj & -4
	xorl	%ebx, %ebx		# i = 0
	movq	%r8, %r13		# r13 = tmp (row 0)
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done

	# zero tmp row i (tmp contents are undefined)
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
	jge	.Lp1_k_init
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_zs

.Lp1_k_init:
	xorl	%ebp, %ebp		# k = 0
	movq	%r10, %r15		# r15 = B (row 0)
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_next_i

	# s = alpha * A[i][k], broadcast to all lanes
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2

	xorl	%eax, %eax		# j = 0
.Lp1_jv:
	cmpq	%r9, %rax
	jge	.Lp1_js
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	(%r13,%rax,8), %ymm5, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%rsi, %rax
	jge	.Lp1_next_k
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	(%r13,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_js

.Lp1_next_k:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	# next row of B (stride nj)
	jmp	.Lp1_k

.Lp1_next_i:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	# next row of tmp (stride nj)
	leaq	(%r14,%rdx,8), %r14	# next row of A (stride nk)
	jmp	.Lp1_i
.Lp1_done:

# ----------------------------------------------------------------------
# Phase 2: D = beta * D + tmp * C
#   rbx = i, r13 = &tmp[i][0], r14 = &D[i][0]
#   rbp = j, r15 = &C[j][0]
#   rax = l, r9 = nl & -4, ymm3 = beta broadcast
# ----------------------------------------------------------------------
	movq	%rcx, %r9
	andq	$-4, %r9		# r9 = nl & -4
	vbroadcastsd %xmm1, %ymm3	# beta in all lanes
	xorl	%ebx, %ebx		# i = 0
	movq	%r8, %r13		# r13 = tmp (row 0)
	movq	%r12, %r14		# r14 = D (row 0)
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done

	# scale D row i by beta
	xorl	%eax, %eax		# l = 0
.Lp2_sv:
	cmpq	%r9, %rax
	jge	.Lp2_ss
	vmulpd	(%r14,%rax,8), %ymm3, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_sv
.Lp2_ss:
	cmpq	%rcx, %rax
	jge	.Lp2_j_init
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_ss

.Lp2_j_init:
	xorl	%ebp, %ebp		# j = 0
	movq	%r11, %r15		# r15 = C (row 0)
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_next_i

	# broadcast tmp[i][j]
	vmovsd	(%r13,%rbp,8), %xmm2
	vbroadcastsd %xmm2, %ymm2

	xorl	%eax, %eax		# l = 0
.Lp2_lv:
	cmpq	%r9, %rax
	jge	.Lp2_ls
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	(%r14,%rax,8), %ymm5, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmpq	%rcx, %rax
	jge	.Lp2_next_j
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	(%r14,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r14,%rax,8)
	incq	%rax
	jmp	.Lp2_ls

.Lp2_next_j:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	# next row of C (stride nl)
	jmp	.Lp2_j

.Lp2_next_i:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	# next row of tmp (stride nj)
	leaq	(%r14,%rcx,8), %r14	# next row of D (stride nl)
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
