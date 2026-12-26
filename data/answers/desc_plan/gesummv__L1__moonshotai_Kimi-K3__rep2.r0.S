	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Register use (all caller-saved; no stack frame, no callee-saved regs):
#   r10 = i (row index)
#   rax = j (column index)
#   r11 = n4 = n & -4  (columns handled by the 4-wide vector loop)
#   rsi/rdx advance by 8*n bytes per row via lea (row pointers)
#   ymm2/ymm3 = vector accumulators for dotA / dotB
#   ymm4/xmm4 = x element buffer
#   ymm5/xmm5 = product / shuffle temporary
#   xmm0 = alpha (read-only throughout), xmm1 = beta (read-only throughout)

gesummv:
	movq	%rdi, %r11
	andq	$-4, %r11			# r11 = n & -4
	xorl	%r10d, %r10d			# i = 0
	testq	%rdi, %rdi
	jle	.Ldone				# defensive guard (contract: n >= 1)

.Lrow:
	# --- per row: zero accumulators and column index ---
	vxorpd	%ymm2, %ymm2, %ymm2		# dotA
	vxorpd	%ymm3, %ymm3, %ymm3		# dotB
	xorl	%eax, %eax			# j = 0
	cmpq	%r11, %rax
	jge	.Lreduce			# skip vector loop if n < 4

	# --- 4-wide vector loop: columns j .. j+3 while j < n4 ---
.Lvec:
	vmovupd	(%r8,%rax,8), %ymm4		# ymm4 = x[j..j+3]
	vmulpd	(%rsi,%rax,8), %ymm4, %ymm5	# A[i][j..j+3] * x[j..j+3]
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm5	# B[i][j..j+3] * x[j..j+3]
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lvec

	# --- horizontal reductions: ymm -> scalar in low lane of xmm ---
.Lreduce:
	# dotA: pair lanes, then add high 64-bit lane into low
	vextractf128	$1, %ymm2, %xmm5
	vaddpd	%xmm5, %xmm2, %xmm2		# lanes: a0+a2, a1+a3
	vunpckhpd	%xmm2, %xmm2, %xmm5	# xmm5 low = xmm2 high lane
	vaddsd	%xmm5, %xmm2, %xmm2		# xmm2 low = full dotA so far

	# dotB, identically
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	cmpq	%rdi, %rax
	jge	.Lfin				# skip tail if j == n

	# --- scalar tail: at most 3 columns (j = n4 .. n-1) ---
.Ltail:
	vmovsd	(%r8,%rax,8), %xmm4		# x[j]
	vmulsd	(%rsi,%rax,8), %xmm4, %xmm5	# A[i][j] * x[j]
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm5	# B[i][j] * x[j]
	vaddsd	%xmm5, %xmm3, %xmm3
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Ltail

	# --- finalize row: tmp[i] = dotA; y[i] = alpha*dotA + beta*dotB ---
.Lfin:
	vmovsd	%xmm2, (%rcx,%r10,8)		# tmp[i] = dotA
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * dotA
	vmulsd	%xmm1, %xmm3, %xmm3		# beta  * dotB
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r10,8)		# y[i]

	# --- advance to next row ---
	leaq	(%rsi,%rdi,8), %rsi		# A row pointer += 8*n
	leaq	(%rdx,%rdi,8), %rdx		# B row pointer += 8*n
	addq	$1, %r10
	cmpq	%rdi, %r10
	jl	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
