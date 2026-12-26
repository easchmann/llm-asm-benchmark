	.file	"mvt.S"
	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (running row ptr)
#   rax = n_vec (n & -4), r10 = i, r11 = j; no callee-saved regs used.
mvt:
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n rounded down to a multiple of 4
	xorl	%r10d, %r10d			# i = 0

.Lrow_loop:
	cmpq	%rdi, %r10
	jge	.Ldone
	vbroadcastsd (%r8,%r10,8), %ymm1	# ymm1 = y_2[i] broadcast to 4 lanes
	vxorpd	%ymm0, %ymm0, %ymm0		# dot-product accumulator = 0
	xorl	%r11d, %r11d			# j = 0

	# --- vector loop: 4 columns per iteration ---
.Lvec_loop:
	cmpq	%rax, %r11
	jge	.Lvec_done
	vmovupd	(%r9,%r11,8), %ymm2		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm3		# y_1[j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0		# acc += A * y_1
	vmovupd	(%rdx,%r11,8), %ymm3		# x2[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm2		# A * y_2[i]
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rdx,%r11,8)		# x2[j..j+3] += A * y_2[i]
	addq	$4, %r11
	jmp	.Lvec_loop
.Lvec_done:

	# --- horizontal reduction of ymm0 into low lane of xmm0 ---
	vextractf128 $1, %ymm0, %xmm4		# xmm4 = lanes 2,3
	vaddpd	%xmm4, %xmm0, %xmm0		# lanes (a0+a2, a1+a3)
	vunpckhpd %xmm0, %xmm0, %xmm4		# xmm4[0] = a1+a3
	vaddsd	%xmm4, %xmm0, %xmm0		# xmm0[0] = a0+a1+a2+a3

	# --- scalar tail: remaining n mod 4 columns (0-3 iterations) ---
.Ltail_loop:
	cmpq	%rdi, %r11
	jge	.Ltail_done
	vmovsd	(%r9,%r11,8), %xmm2		# a = A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm3	# a * y_1[j]
	vaddsd	%xmm3, %xmm0, %xmm0		# dot += a * y_1[j]
	vmovsd	(%rdx,%r11,8), %xmm3		# x2[j]
	vmulsd	%xmm2, %xmm1, %xmm2		# a * y_2[i]
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rdx,%r11,8)		# x2[j] += a * y_2[i]
	incq	%r11
	jmp	.Ltail_loop
.Ltail_done:

	# --- x1[i] += dot ---
	vmovsd	(%rsi,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9		# advance A row pointer by n*8 bytes
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
