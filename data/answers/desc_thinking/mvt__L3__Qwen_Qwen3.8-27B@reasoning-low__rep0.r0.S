	.globl mvt
	.type mvt, @function

mvt:
	push   %rbx
	push   %r12
	push   %r13
	push   %r14
	push   %r15

	mov    %rdi, %r12      # r12 = n
	mov    %rsi, %r13      # r13 = x1
	mov    %rdx, %r14      # r14 = x2
	mov    %rcx, %r15      # r15 = y_1
	# %r8 = y_2, %r9 = A

	xor    %ebx, %ebx      # j = 0

.Lrow_loop:
	# r11 = &A[j*n]
	mov    %rbx, %r10
	imul   %r12, %r10
	shl    %r10, $3
	lea    (%r9, %r10), %r11

	# Broadcast y_2[j] into ymm1
	vbroadcastsd %ymm1, (%r8, %rbx, 8)

	# Initialize accumulators
	vxorps %ymm0, %ymm0, %ymm0   # vector x1 accumulator
	vxorps %xmm4, %xmm4, %xmm4   # scalar x1 remainder accumulator

	# Vector loop limit = (n/4)*4
	mov    %r12, %rax
	shr    %rax, $2
	shl    %rax, $2

	xor    %r10d, %r10d    # i = 0

.Lvec_inner:
	cmp    %rax, %r10
	jae    .Lscalar_inner

	# Load 4 doubles from A[j][i..i+3]
	vmovupd %ymm2, (%r11, %r10, 8)

	# x1 accumulation: ymm0 += A[j][i..i+3] * y_1[i..i+3]
	vmulpd %ymm3, %ymm2, (%r15, %r10, 8)
	vaddpd %ymm0, %ymm0, %ymm3

	# x2 scatter-add: x2[i..i+3] += A[j][i..i+3] * y_2[j]
	vmulpd %ymm3, %ymm2, %ymm1
	vaddpd %ymm3, %ymm3, (%r14, %r10, 8)
	vmovupd (%r14, %r10, 8), %ymm3

	add    $4, %r10
	jmp    .Lvec_inner

.Lscalar_inner:
	cmp    %r12, %r10
	jae    .Lreduce

	# Load A[j][i]
	vmovsd %xmm2, (%r11, %r10, 8)

	# x1 remainder: xmm4 += A[j][i] * y_1[i]
	vmulsd %xmm3, %xmm2, (%r15, %r10, 8)
	vaddsd %xmm4, %xmm4, %xmm3

	# x2: x2[i] += A[j][i] * y_2[j]
	vmulsd %xmm3, %xmm2, (%r8, %rbx, 8)
	vaddsd %xmm3, %xmm3, (%r14, %r10, 8)
	vmovsd %xmm3, (%r14, %r10, 8)

	inc    %r10
	jmp    .Lscalar_inner

.Lreduce:
	# Reduce ymm0 [a0,a1,a2,a3] to scalar sum
	movdqa   %xmm0, %xmm2             # xmm2 = [a0, a1]
	vextractf128 %ymm0, %xmm3, $1     # xmm3 = [a2, a3]
	vaddpd   %xmm2, %xmm3, %xmm2      # xmm2 = [a0+a2, a1+a3]
	vshufpd  %xmm2, %xmm2, %xmm3, $1  # xmm3 = [a1+a3, a0+a2, a0+a2, a0+a2]
	vaddpd   %xmm2, %xmm3, %xmm2      # xmm2[0] = a0+a1+a2+a3

	# Add scalar remainder and existing x1[j]
	vaddsd   %xmm4, %xmm2, %xmm2      # xmm2[0] += remainder
	vaddsd   %xmm2, (%r13, %rbx, 8), %xmm2  # xmm2[0] += x1[j]
	vmovsd   %xmm2, (%r13, %rbx, 8)   # x1[j] = ...

	# Next row
	inc    %rbx
	cmp    %r12, %rbx
	jb     .Lrow_loop

	pop    %r15
	pop    %r14
	pop    %r13
	pop    %r12
	pop    %rbx
	ret

	.size mvt, .-mvt
