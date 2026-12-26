	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# Inputs (System V x86-64):
	# rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
	# xmm0 = alpha, xmm1 = beta

	# Save pointers in callee-saved registers (we will modify rsi/rdx)
	movq  %rsi, %r12          # A base
	movq  %rdx, %r13          # B base
	movq  %rcx, %r14          # tmp base
	movq  %r8,  %r15          # x base
	movq  %r9,  %r16          # y base

	# stride = 8*n bytes
	movq  %rdi, %r11
	imulq $8, %r11            # r11 = 8*n

	movq  %rdi, %r10          # r10 = i (outer loop index)

.Louter_loop:
	cmpq  %rdi, %r10
	jge   .Louter_done

	# Compute row pointers: rax = i * 8*n
	movq  %r10, %rax
	imulq %r11, %rax
	lea   (%r12, %rax), %rsi  # rsi = A_row
	lea   (%r13, %rax), %rdx  # rdx = B_row

	# Accumulators
	vxorps %ymm2, %ymm2, %ymm2   # sum_A
	vxorps %ymm3, %ymm3, %ymm3   # sum_B

	# j index
	movq  $0, %rbp              # rbp = j

	# Vectorized inner loop: process 4 doubles at a time
	movq  %rdi, %r8             # r8 = n
	shrq  $2, %r8               # r8 = n/4 (number of 4-element blocks)

.Lvec_inner:
	testq %r8, %r8
	jz    .Lscalar_inner

	# Load x[j..j+3]
	lea   (%r15, %rbp, 8), %rax   # rax = x + j*8
	vmovupd (%rax), %ymm4

	# Load A_row[j..j+3]
	lea   (%rsi, %rbp, 8), %rcx
	vmovupd (%rcx), %ymm5

	# Load B_row[j..j+3]
	lea   (%rdx, %rbp, 8), %rcx
	vmovupd (%rcx), %ymm6

	# Multiply and accumulate
	vmulpd %ymm4, %ymm5, %ymm5     # A*x
	vaddpd %ymm5, %ymm2, %ymm2     # sum_A += A*x

	vmulpd %ymm4, %ymm6, %ymm6     # B*x
	vaddpd %ymm6, %ymm3, %ymm3     # sum_B += B*x

	addq  $4, %rbp
	decq  %r8
	jmp   .Lvec_inner

.Lscalar_inner:
	movq  %rdi, %r8               # r8 = n (for comparison)

.Lscalar_loop:
	cmpq  %r8, %rbp
	jge   .Linner_done

	# Scalar element j
	lea   (%r15, %rbp, 8), %rax   # x[j]
	lea   (%rsi, %rbp, 8), %rcx   # A[i][j]
	lea   (%rdx, %rbp, 8), %rdi   # B[i][j]

	vmovsd (%rax), %xmm4
	vmovsd (%rcx), %xmm5
	vmovsd (%rdi), %xmm6

	vmulsd %xmm4, %xmm5, %xmm5    # A*x
	vaddsd %xmm5, %xmm2, %xmm2    # sum_A += A*x

	vmulsd %xmm4, %xmm6, %xmm6    # B*x
	vaddsd %xmm6, %xmm3, %xmm3    # sum_B += B*x

	addq  $1, %rbp
	jmp   .Lscalar_loop

.Linner_done:
	# Reduce ymm2 (sum_A = [a0,a1,a2,a3]) to scalar in xmm7
	vextractf128 $1, %ymm2, %xmm4   # xmm4 = [a2, a3]
	vaddpd       %xmm4, %xmm2, %xmm2 # xmm2 = [a0+a2, a1+a3, ...]
	vpermilpd    $0x01, %xmm2, %xmm4 # xmm4 = [a1+a3, a0+a2, ...]
	vaddsd       %xmm4, %xmm2, %xmm7 # xmm7 = (a0+a2) + (a1+a3) = sum_A

	# Reduce ymm3 (sum_B = [b0,b1,b2,b3]) to scalar in xmm8
	vextractf128 $1, %ymm3, %xmm4   # xmm4 = [b2, b3]
	vaddpd       %xmm4, %xmm3, %xmm3 # xmm3 = [b0+b2, b1+b3, ...]
	vpermilpd    $0x01, %xmm3, %xmm4 # xmm4 = [b1+b3, b0+b2, ...]
	vaddsd       %xmm4, %xmm3, %xmm8 # xmm8 = sum_B

	# tmp[i] = sum_A
	movq   %r10, %rax
	lea    (%r14, %rax, 8), %rax
	vmovsd %xmm7, (%rax)

	# y[i] = alpha * sum_A + beta * sum_B
	vmulsd %xmm0, %xmm7, %xmm5    # alpha * sum_A
	vmulsd %xmm1, %xmm8, %xmm6    # beta * sum_B
	vaddsd %xmm5, %xmm6, %xmm6    # result

	# Store y[i]
	movq   %r10, %rax
	lea    (%r16, %rax, 8), %rax
	vmovsd %xmm6, (%rax)

	addq   $1, %r10
	jmp    .Louter_loop

.Louter_done:
	vzeroupper
	ret

	.size gesummv, .-gesummv
