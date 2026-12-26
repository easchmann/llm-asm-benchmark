	.text
	.globl	mm2

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register arguments (System V):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
# Stack arguments (after the 6 pushes below, 48 bytes):
#   B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)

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

# ---------------- Phase 1: tmp = alpha * A * B ----------------
	movq	%r9, %r14		# r14 = pointer to row i of A
	movq	%r8, %r13		# r13 = pointer to row i of tmp
	movq	%rsi, %r9
	andq	$-4, %r9		# r9 = nj & -4 (vector bound over rows of length nj)
	xorl	%ebx, %ebx		# i = 0

.L1_i:
	cmpq	%rdi, %rbx
	jge	.L1_done

	# zero tmp row i (contents of tmp are undefined)
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm4, %ymm4, %ymm4
.L1_zero_vec:
	cmpq	%r9, %rax
	jge	.L1_zero_tail
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_zero_vec
.L1_zero_tail:
	cmpq	%rsi, %rax
	jge	.L1_zero_done
	vmovsd	%xmm4, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L1_zero_tail
.L1_zero_done:

	# for k = 0 .. nk-1: tmp[i][:] += alpha * A[i][k] * B[k][:]
	xorl	%ebp, %ebp		# k = 0
	movq	%r10, %r15		# r15 = pointer to row k of B
.L1_k:
	cmpq	%rdx, %rbp
	jge	.L1_k_done
	vmulsd	(%r14,%rbp,8), %xmm0, %xmm2	# s = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax		# j = 0
.L1_j_vec:
	cmpq	%r9, %rax
	jge	.L1_j_tail
	vmulpd	(%r15,%rax,8), %ymm2, %ymm4
	vaddpd	(%r13,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_j_vec
.L1_j_tail:
	cmpq	%rsi, %rax
	jge	.L1_j_done
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.L1_j_tail
.L1_j_done:
	addq	$1, %rbp
	leaq	(%r15,%rsi,8), %r15	# next row of B
	jmp	.L1_k
.L1_k_done:

	addq	$1, %rbx
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rdx,8), %r14	# next row of A
	jmp	.L1_i
.L1_done:

# ---------------- Phase 2: D = beta * D + tmp * C ----------------
	vbroadcastsd	%xmm1, %ymm3	# ymm3 = beta broadcast
	movq	%rcx, %r9
	andq	$-4, %r9		# r9 = nl & -4 (vector bound over rows of length nl)
	movq	%r8, %r13		# r13 = pointer to row i of tmp
	movq	%r12, %r14		# r14 = pointer to row i of D
	xorl	%ebx, %ebx		# i = 0

.L2_i:
	cmpq	%rdi, %rbx
	jge	.L2_done

	# scale D row i by beta
	xorl	%eax, %eax		# l = 0
.L2_scale_vec:
	cmpq	%r9, %rax
	jge	.L2_scale_tail
	vmulpd	(%r14,%rax,8), %ymm3, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.L2_scale_vec
.L2_scale_tail:
	cmpq	%rcx, %rax
	jge	.L2_scale_done
	vmulsd	(%r14,%rax,8), %xmm3, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.L2_scale_tail
.L2_scale_done:

	# for j = 0 .. nj-1: D[i][:] += tmp[i][j] * C[j][:]
	xorl	%ebp, %ebp		# j = 0
	movq	%r11, %r15		# r15 = pointer to row j of C
.L2_j:
	cmpq	%rsi, %rbp
	jge	.L2_j_done
	vbroadcastsd	(%r13,%rbp,8), %ymm2	# broadcast tmp[i][j]
	xorl	%eax, %eax		# l = 0
.L2_l_vec:
	cmpq	%r9, %rax
	jge	.L2_l_tail
	vmulpd	(%r15,%rax,8), %ymm2, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.L2_l_vec
.L2_l_tail:
	cmpq	%rcx, %rax
	jge	.L2_l_done
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.L2_l_tail
.L2_l_done:
	addq	$1, %rbp
	leaq	(%r15,%rcx,8), %r15	# next row of C
	jmp	.L2_j
.L2_j_done:

	addq	$1, %rbx
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rcx,8), %r14	# next row of D
	jmp	.L2_i
.L2_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
