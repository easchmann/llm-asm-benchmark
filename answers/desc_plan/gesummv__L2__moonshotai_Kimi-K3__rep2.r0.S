# gesummv.S -- y = alpha*A*x + beta*B*x   (x86-64, System V, GNU as, AT&T)
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Register/arg map (SysV AMD64):
#   rdi = n      xmm0 = alpha   xmm1 = beta
#   rsi = A      rdx = B        rcx = tmp     r8 = x    r9 = y
#
# Internal use:
#   r11 = L = 8*n          (row length/stride in bytes)
#   rbx = V = L & -32      (bytes covered by 4-wide vector loop; callee-saved)
#   r10 = i (row index)
#   rax = byte offset within current row
#   ymm0/ymm1 = A*x / B*x accumulators, ymm3 = x block, ymm2/ymm4 = A/B blocks
#   xmm6 = alpha, xmm7 = beta (copies, made before xmm0/xmm1 are reused)

	.text
	.p2align 4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx			# only callee-saved register we use

	movq	%rdi, %r11
	shlq	$3, %r11		# r11 = L = 8*n
	movq	%r11, %rbx
	andq	$-32, %rbx		# rbx = V = 32 * floor(n/4)

	vmovapd	%xmm0, %xmm6		# save alpha
	vmovapd	%xmm1, %xmm7		# save beta

	xorq	%r10, %r10		# i = 0 (rsi/rdx already point at row 0)

	.p2align 4
.Louter:
	vxorpd	%ymm0, %ymm0, %ymm0	# A*x accumulator = 0
	vxorpd	%ymm1, %ymm1, %ymm1	# B*x accumulator = 0
	xorq	%rax, %rax		# offset = 0

	cmpq	%rbx, %rax		# enter vector loop only if any
	jae	.Lreduce

# --- 4-wide inner loop: runs exactly floor(n/4) times ----------------------
	.p2align 4
.Lvec:
	vmovupd	(%r8,%rax), %ymm3	# x[j..j+3]
	vmovupd	(%rsi,%rax), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# accA += Aij * xj
	vmovupd	(%rdx,%rax), %ymm4	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1	# accB += Bij * xj
	addq	$32, %rax
	cmpq	%rbx, %rax
	jb	.Lvec

# --- horizontal reduction of the 4 lanes to scalar xmm0/xmm1 --------------
.Lreduce:
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0	# (a0+a2, a1+a3)
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	# sA = a0+a2 + a1+a3

	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	# sB

# --- scalar tail: runs exactly n mod 4 times (0..3) -----------------------
	.p2align 4
.Ltail:
	cmpq	%r11, %rax
	jae	.Lstore
	vmovsd	(%r8,%rax), %xmm3	# x[j]
	vmovsd	(%rsi,%rax), %xmm2	# A[i][j]
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	# sA += Aij * xj
	vmovsd	(%rdx,%rax), %xmm2	# B[i][j]
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	# sB += Bij * xj
	addq	$8, %rax
	jmp	.Ltail

# --- stores: tmp[i] = sA; y[i] = alpha*sA + beta*sB -----------------------
.Lstore:
	vmovsd	%xmm0, (%rcx,%r10,8)	# tmp[i] = sA
	vmulsd	%xmm6, %xmm0, %xmm2	# alpha * sA
	vmulsd	%xmm7, %xmm1, %xmm5	# beta  * sB
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)	# y[i] = alpha*sA + beta*sB

	addq	%r11, %rsi		# next row of A
	addq	%r11, %rdx		# next row of B
	addq	$1, %r10
	cmpq	%rdi, %r10
	jb	.Louter

	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
