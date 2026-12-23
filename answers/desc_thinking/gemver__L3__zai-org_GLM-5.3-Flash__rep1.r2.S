# gemver kernel (PolyBench style), GNU assembler, AT&T syntax, System V x86-64
# Uses SSE2/AVX/AVX2 (no AVX-512, no FMA).
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# Argument registers (System V):
#   n -> rdi,   alpha -> xmm0, beta -> xmm1, A -> rsi,
#   u1 -> rdx,  v1 -> rcx,     u2 -> r8,     v2 -> r9,
#   w -> stack arg 1, x -> stack arg 2, y -> stack arg 3, z -> stack arg 4
#   (stack args at 16/24/32/40(%rbp) after pushing rbp)
#
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Step 2: x[i]    += beta * sum_j A[j][i]*y[j]  (loop over rows j)
#         x[i]    += z[i]
# Step 3: w[i]    += alpha * sum_j A[i][j]*x[j]

	.text
	.globl gemver
	.p2align 4
gemver:
	pushq %rbp
	movq  %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq  $40, %rsp			# rsp keeps 16-byte alignment

	# Save used register args to callee-saved slots
	vmovsd %xmm0, 24(%rsp)		# save alpha
	vmovsd %xmm1, 32(%rsp)		# save beta
	movq  %rsi, %rbx		# rbx = A
	movq  %rdx, (%rsp)		# (%rsp)   = u1
	movq  %rcx, %r12		# r12 = v1
	movq  %r8,  8(%rsp)		# 8(%rsp)  = u2
	movq  %r9,  %r13		# r13 = v2
	movq  24(%rbp), %r14		# r14 = x
	movq  32(%rbp), %r15		# r15 = y
	movq  %rdi, %r10		# r10 = n
	leaq  0(,%r10,8), %r8		# r8 = n*8 (bytes per row)

# ---------------------------------------------------------------- Step 1
	movq  %r10, %rax		# row counter i
	movq  %rbx, %r11		# current row of A
	movq  (%rsp), %rcx		# u1 pointer
	movq  8(%rsp), %r9		# u2 pointer
.L1row:
	vbroadcastsd (%rcx), %ymm2	# b1 = u1[i]
	vbroadcastsd (%r9),  %ymm3	# b2 = u2[i]
	xorl  %esi, %esi
.L1v64:
	leaq  64(%rsi), %rdx
	cmpq  %r8, %rdx
	ja    .L1v32
	vmovupd   (%r11,%rsi), %ymm0
	vmulpd    (%r12,%rsi), %ymm2, %ymm1
	vaddpd    %ymm1, %ymm0, %ymm0
	vmulpd    (%r13,%rsi), %ymm3, %ymm1
	vaddpd    %ymm1, %ymm0, %ymm0
	vmovupd   %ymm0, (%r11,%rsi)
	vmovupd   32(%r11,%rsi), %ymm0
	vmulpd    32(%r12,%rsi), %ymm2, %ymm1
	vaddpd    %ymm1, %ymm0, %ymm0
	vmulpd    32(%r13,%rsi), %ymm3, %ymm1
	vaddpd    %ymm1, %ymm0, %ymm0
	vmovupd   %ymm0, 32(%r11,%rsi)
	addq  $64, %rsi
	jmp   .L1v64
.L1v32:
	leaq  32(%rsi), %rdx
	cmpq  %r8, %rdx
	ja    .L1tail
	vmovupd   (%r11,%rsi), %ymm0
	vmulpd    (%r12,%rsi), %ymm2, %ymm1
	vaddpd    %ymm1, %ymm0, %ymm0
	vmulpd    (%r13,%rsi), %ymm3, %ymm1
	vaddpd    %ymm1, %ymm0, %ymm0
	vmovupd   %ymm0, (%r11,%rsi)
	addq  $32, %rsi
.L1tail:
	cmpq  %r8, %rsi
	jae   .L1next
.L1tloop:
	vmulsd    (%r12,%rsi), %xmm2, %xmm0
	vmulsd    (%r13,%rsi), %xmm3, %xmm1
	vaddsd    %xmm1, %xmm0, %xmm0
	vmovsd    (%r11,%rsi), %xmm4
	vaddsd    %xmm0, %xmm4, %xmm0
	vmovsd    %xmm0, (%r11,%rsi)
	addq  $8, %rsi
	cmpq  %r8, %rsi
	jb    .L1tloop
.L1next:
	leaq  (%r11,%r10,8), %r11	# next row of A
	addq  $8, %rcx
	addq  $8, %r9
	decq  %rax
	jne   .L1row

# ---------------------------------------------------------------- Step 2
	vmovsd 32(%rsp), %xmm1		# beta
	movq  %rbx, %r11		# current row of A
	movq  %r10, %rax		# row counter j
.L2row:
	vmulsd    (%r15), %xmm1, %xmm2	# s = beta * y[j]
	vbroadcastsd %xmm2, %ymm3	# broadcast s to all lanes
	xorl  %esi, %esi
.L2v64:
	leaq  64(%rsi), %rdx
	cmpq  %r8, %rdx
	ja    .L2v32
	vmulpd    (%r11,%rsi), %ymm3, %ymm0
	vaddpd    (%r14,%rsi), %ymm0, %ymm0
	vmovupd   %ymm0, (%r14,%rsi)
	vmulpd    32(%r11,%rsi), %ymm3, %ymm0
	vaddpd    32(%r14,%rsi), %ymm0, %ymm0
	vmovupd   %ymm0, 32(%r14,%rsi)
	addq  $64, %rsi
	jmp   .L2v64
.L2v32:
	leaq  32(%rsi), %rdx
	cmpq  %r8, %rdx
	ja    .L2tail
	vmulpd    (%r11,%rsi), %ymm3, %ymm0
	vaddpd    (%r14,%rsi), %ymm0, %ymm0
	vmovupd   %ymm0, (%r14,%rsi)
	addq  $32, %rsi
.L2tail:
	cmpq  %r8, %rsi
	jae   .L2next
.L2tloop:
	vmulsd    (%r11,%rsi), %xmm3, %xmm0
	vaddsd    (%r14,%rsi), %xmm0, %xmm0
	vmovsd    %xmm0, (%r14,%rsi)
	addq  $8, %rsi
	cmpq  %r8, %rsi
	jb    .L2tloop
.L2next:
	leaq  (%r11,%r10,8), %r11
	addq  $8, %r15
	decq  %rax
	jne   .L2row

	# x[i] += z[i]
	movq  40(%rbp), %rdx		# z
	xorl  %esi, %esi
.L2zv64:
	leaq  64(%rsi), %rax
	cmpq  %r8, %rax
	ja    .L2zv32
	vmovupd   (%rdx,%rsi), %ymm0
	vaddpd    (%r14,%rsi), %ymm0, %ymm0
	vmovupd   %ymm0, (%r14,%rsi)
	vmovupd   32(%rdx,%rsi), %ymm0
	vaddpd    32(%r14,%rsi), %ymm0, %ymm0
	vmovupd   %ymm0, 32(%r14,%rsi)
	addq  $64, %rsi
	jmp   .L2zv64
.L2zv32:
	leaq  32(%rsi), %rax
	cmpq  %r8, %rax
	ja    .L2ztail
	vmovupd   (%rdx,%rsi), %ymm0
	vaddpd    (%r14,%rsi), %ymm0, %ymm0
	vmovupd   %ymm0, (%r14,%rsi)
	addq  $32, %rsi
.L2ztail:
	cmpq  %r8, %rsi
	jae   .L2zdone
.L2ztloop:
	vmovsd    (%rdx,%rsi), %xmm0
	vaddsd    (%r14,%rsi), %xmm0, %xmm0
	vmovsd    %xmm0, (%r14,%rsi)
	addq  $8, %rsi
	cmpq  %r8, %rsi
	jb    .L2ztloop
.L2zdone:

# ---------------------------------------------------------------- Step 3
	movq  16(%rbp), %r13		# w
	movq  %rbx, %r11		# current row of A
	movq  %r10, %rax		# row counter i
.L3row:
	vxorps %ymm4, %ymm4, %ymm4	# acc lane-block 1
	vxorps %ymm6, %ymm6, %ymm6	# acc lane-block 2
	vxorps %xmm5, %xmm5, %xmm5	# scalar tail acc
	xorl  %esi, %esi
.L3v64:
	leaq  64(%rsi), %rdx
	cmpq  %r8, %rdx
	ja    .L3v32
	vmovupd   (%r11,%rsi), %ymm0
	vmulpd    (%r14,%rsi), %ymm0, %ymm0
	vaddpd    %ymm0, %ymm4, %ymm4
	vmovupd   32(%r11,%rsi), %ymm0
	vmulpd    32(%r14,%rsi), %ymm0, %ymm0
	vaddpd    %ymm0, %ymm6, %ymm6
	addq  $64, %rsi
	jmp   .L3v64
.L3v32:
	leaq  32(%rsi), %rdx
	cmpq  %r8, %rdx
	ja    .L3tail
	vmovupd   (%r11,%rsi), %ymm0
	vmulpd    (%r14,%rsi), %ymm0, %ymm0
	vaddpd    %ymm0, %ymm4, %ymm4
	addq  $32, %rsi
.L3tail:
	cmpq  %r8, %rsi
	jae   .L3hadd
.L3tloop:
	vmovsd    (%r11,%rsi), %xmm0
	vmulsd    (%r14,%rsi), %xmm0, %xmm0
	vaddsd    %xmm0, %xmm5, %xmm5
	addq  $8, %rsi
	cmpq  %r8, %rsi
	jb    .L3tloop
.L3hadd:
	vaddpd    %ymm6, %ymm4, %ymm4
	vextractf128 $1, %ymm4, %xmm1
	vaddpd    %xmm1, %xmm4, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd    %xmm1, %xmm0, %xmm0
	vaddsd    %xmm5, %xmm0, %xmm0	# full dot product
	vmulsd    24(%rsp), %xmm0, %xmm0	# * alpha
	vaddsd    (%r13), %xmm0, %xmm0	# + w[i]
	vmovsd    %xmm0, (%r13)
	leaq  (%r11,%r10,8), %r11
	addq  $8, %r13
	decq  %rax
	jne   .L3row

	vzeroupper
	addq  $40, %rsp
	popq  %r15
	popq  %r14
	popq  %r13
	popq  %r12
	popq  %rbx
	popq  %rbp
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
	.section .note.GNU-noavx512,"",@progbits
