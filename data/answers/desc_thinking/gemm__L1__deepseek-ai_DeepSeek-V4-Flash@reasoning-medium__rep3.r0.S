	.text
	.globl gemm

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

gemm:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save runtime dimensions and base pointers
	movq	%rdi, %r12	# ni
	movq	%rsi, %r13	# nj
	movq	%rdx, %r14	# nk
	movq	%rcx, %r15	# C
	movq	%r8,  %rbx	# A
	movq	%r9,  %rbp	# B

	# Allocate space for alpha and beta
	subq	$32, %rsp
	movsd	%xmm0, (%rsp)	# store alpha
	movsd	%xmm1, 8(%rsp)	# store beta

	# Outer loop over rows i
	movq	$0, %r11		# i = 0
.Lrow_loop:
	cmpq	%r12, %r11
	jge	.Lend

	# Compute C_row = C + i*nj
	movq	%r11, %r10
	imulq	%r13, %r10		# r10 = i*nj
	leaq	(%r15,%r10,8), %rax	# rax = C_row

	# Scale C_row by beta: C[i][j] = beta * C[i][j]
	movq	$0, %rsi		# j = 0
.Lscale_vec:
	leaq	4(%rsi), %rcx		# j+4
	cmpq	%r13, %rcx
	jg	.Lscale_rem		# if j+4 > nj, go to scalar
	vmovupd	(%rax,%rsi,8), %ymm2
	vbroadcastsd 8(%rsp), %ymm3	# load beta, broadcast
	vmulpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax,%rsi,8)
	addq	$4, %rsi
	jmp	.Lscale_vec

.Lscale_rem:
.Lscale_scalar:
	cmpq	%r13, %rsi
	jge	.Lscale_done
	movsd	(%rax,%rsi,8), %xmm4
	mulsd	8(%rsp), %xmm4		# multiply by beta
	movsd	%xmm4, (%rax,%rsi,8)
	incq	%rsi
	jmp	.Lscale_scalar
.Lscale_done:

	# Now for each k: C_row += alpha * A[i,k] * B[k, :]
	# Compute A_row = A + i*nk
	movq	%r11, %r10
	imulq	%r14, %r10		# i*nk
	leaq	(%rbx,%r10,8), %rdx	# rdx = A_row

	movq	$0, %rsi		# k = 0
.Lk_loop:
	cmpq	%r14, %rsi
	jge	.Lrow_done

	# tmp = alpha * A[i,k]
	movsd	(%rdx,%rsi,8), %xmm4
	mulsd	(%rsp), %xmm4		# * alpha
	vbroadcastsd %xmm4, %ymm5	# broadcast tmp to ymm5

	# Compute B_row = B + k*nj
	movq	%rsi, %rcx
	imulq	%r13, %rcx		# k*nj
	leaq	(%rbp,%rcx,8), %rdi	# rdi = B_row

	# Inner j loop (vectorised)
	movq	$0, %rcx		# j = 0
.Lj_vec:
	leaq	4(%rcx), %r8		# j+4
	cmpq	%r13, %r8
	jg	.Lj_rem
	vmovupd	(%rax,%rcx,8), %ymm0	# C[j:j+4]
	vmovupd	(%rdi,%rcx,8), %ymm1	# B[k][j:j+4]
	vmulpd	%ymm5, %ymm1, %ymm1	# tmp * B
	vaddpd	%ymm1, %ymm0, %ymm0	# C += tmp*B
	vmovupd	%ymm0, (%rax,%rcx,8)
	addq	$4, %rcx
	jmp	.Lj_vec

.Lj_rem:
.Lj_scalar:
	cmpq	%r13, %rcx
	jge	.Lj_done
	movsd	(%rax,%rcx,8), %xmm0	# C[j]
	movsd	(%rdi,%rcx,8), %xmm1	# B[k][j]
	mulsd	%xmm4, %xmm1		# tmp * B
	addsd	%xmm1, %xmm0		# C += tmp*B
	movsd	%xmm0, (%rax,%rcx,8)
	incq	%rcx
	jmp	.Lj_scalar
.Lj_done:

	incq	%rsi			# k++
	jmp	.Lk_loop

.Lrow_done:
	incq	%r11			# i++
	jmp	.Lrow_loop

.Lend:
	# Restore stack and callee-saved registers
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size gemm, .-gemm
