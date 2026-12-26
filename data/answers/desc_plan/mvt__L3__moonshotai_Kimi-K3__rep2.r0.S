	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#	rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
#	x1[i] += sum_j A[i*n+j] * y_1[j]
#	x2[j] += sum_i A[i*n+j] * y_2[i]
#
# Leaf function: uses only caller-saved registers, no stack frame,
# no calls, AVX only (no FMA, no AVX-512).

mvt:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n4 = n rounded down to multiple of 4

	xorl	%r10d, %r10d		# r10 = i = 0
	testq	%rdi, %rdi
	jle	.Ldone

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = dot-product accumulator = 0
	vbroadcastsd (%r8,%r10,8), %ymm1	# ymm1 = y_2[i] in all 4 lanes
	xorl	%r11d, %r11d		# r11 = j = 0

# --- vector inner loop: 4 doubles at a time, j < n4 ---
.Lvec:
	cmpq	%rax, %r11
	jge	.Lreduce

	vmovupd	(%r9,%r11,8), %ymm2	# ymm2 = A[i][j..j+3]

	vmulpd	(%rcx,%r11,8), %ymm2, %ymm3	# A row * y_1
	vaddpd	%ymm3, %ymm0, %ymm0	# accumulate dot product

	vmulpd	%ymm2, %ymm1, %ymm3	# A row * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm3, %ymm3	# + x2[j..j+3]
	vmovupd	%ymm3, (%rdx,%r11,8)	# store rank-1 update

	addq	$4, %r11
	jmp	.Lvec

# --- horizontal reduction of ymm0 to scalar in low lane of xmm0 ---
.Lreduce:
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0	# low = lane0+lane2, high = lane1+lane3
	vunpckhpd %xmm0, %xmm0, %xmm2	# xmm2 low = former high lane
	vaddsd	%xmm2, %xmm0, %xmm0	# xmm0 low = full 4-wide partial sum

# --- scalar tail: n mod 4 remaining elements, j < n ---
.Ltail:
	cmpq	%rdi, %r11
	jge	.Lfinish

	vmovsd	(%r9,%r11,8), %xmm2	# xmm2 = A[i][j]

	vmulsd	(%rcx,%r11,8), %xmm2, %xmm3	# A[i][j] * y_1[j]
	vaddsd	%xmm3, %xmm0, %xmm0	# accumulate dot product

	vmulsd	%xmm2, %xmm1, %xmm3	# A[i][j] * y_2[i] (xmm1 low lane)
	vaddsd	(%rdx,%r11,8), %xmm3, %xmm3	# + x2[j]
	vmovsd	%xmm3, (%rdx,%r11,8)	# store rank-1 update

	addq	$1, %r11
	jmp	.Ltail

# --- commit x1[i] and advance to next row ---
.Lfinish:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	# dot product + x1[i]
	vmovsd	%xmm0, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9	# r9 += 8*n : next row of A
	addq	$1, %r10
	cmpq	%rdi, %r10
	jl	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
