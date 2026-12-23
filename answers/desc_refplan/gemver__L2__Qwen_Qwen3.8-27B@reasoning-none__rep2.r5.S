	.text
	.globl gemver
	.type gemver, @function

gemver:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11

	# After 7 pushes (56 bytes), stack layout:
	# 56(%rsp) = w
	# 64(%rsp) = x
	# 72(%rsp) = y
	# 80(%rsp) = z

	movq    56(%rsp), %r10        # w
	movq    64(%rsp), %r11        # x
	movq    72(%rsp), %rbx        # y
	movq    80(%rsp), %r12        # z

	# alpha in xmm0, beta in xmm1

	movq    %rdi, %r13            # n
	movq    %rcx, %r14            # v1 base
	movq    %r9,  %r15            # v2 base

	# ========================================
	# Step 1: A += u1 v1^T + u2 v2^T
	# ========================================
	movq    $0, %rax

.Ls1_row:
	cmpq    %r13, %rax
	jge     .Ls2_start

	movsd   (%rdx, %rax, 8), %xmm2
	movsd   (%r8,  %rax, 8), %xmm3
	vbroadcastsd %xmm2, %ymm2
	vbroadcastsd %xmm3, %ymm3

	movq    %rax, %r12
	imulq   %r13, %r12
	shlq    $3, %r12
	addq    %rsi, %r12

	movq    %r13, %rcx
	andq    $-4, %rcx
	movq    $0, %rdi

.Ls1_vec:
	cmpq    %rcx, %rdi
	jge     .Ls1_tail
	vmovupd (%r14, %rdi, 8), %ymm4
	vmovupd (%r15, %rdi, 8), %ymm5
	vmulpd  %ymm2, %ymm4, %ymm4
	vmulpd  %ymm3, %ymm5, %ymm5
	vaddpd  %ymm5, %ymm4, %ymm4
	vaddpd  (%r12, %rdi, 8), %ymm4, %ymm4
	vmovupd %ymm4, (%r12, %rdi, 8)
	addq    $4, %rdi
	jmp     .Ls1_vec

.Ls1_tail:
	cmpq    %r13, %rcx
	je      .Ls1_next_row
	movq    %rcx, %rdi

.Ls1_tail_loop:
	cmpq    %r13, %rdi
	jge     .Ls1_next_row
	movsd   (%r14, %rdi, 8), %xmm4
	movsd   (%r15, %rdi, 8), %xmm5
	movsd   (%r12, %rdi, 8), %xmm6
	mulsd   %xmm2, %xmm4
	mulsd   %xmm3, %xmm5
	addsd   %xmm5, %xmm4
	addsd   %xmm4, %xmm6
	movsd   %xmm6, (%r12, %rdi, 8)
	addq    $1, %rdi
	jmp     .Ls1_tail_loop

.Ls1_next_row:
	addq    $1, %rax
	jmp     .Ls1_row

	# ========================================
	# Step 2: x += beta * A^T * y
	# ========================================
.Ls2_start:
	# beta is in xmm1
	movq    $0, %rax

.Ls2_row:
	cmpq    %r13, %rax
	jge     .Ls3_start

	movsd   (%rbx, %rax, 8), %xmm2
	mulsd   %xmm1, %xmm2
	vbroadcastsd %xmm2, %ymm2

	movq    %rax, %r12
	imulq   %r13, %r12
	shlq    $3, %r12
	addq    %rsi, %r12

	movq    %r13, %rcx
	andq    $-4, %rcx
	movq    $0, %rdi

.Ls2_vec:
	cmpq    %rcx, %rdi
	jge     .Ls2_tail
	vmovupd (%r12, %rdi, 8), %ymm4
	vmulpd  %ymm2, %ymm4, %ymm4
	vaddpd  (%r11, %rdi, 8), %ymm4, %ymm4
	vmovupd %ymm4, (%r11, %rdi, 8)
	addq    $4, %rdi
	jmp     .Ls2_vec

.Ls2_tail:
	cmpq    %r13, %rcx
	je      .Ls2_next_row
	movq    %rcx, %rdi

.Ls2_tail_loop:
	cmpq    %r13, %rdi
	jge     .Ls2_next_row
	movsd   (%r12, %rdi, 8), %xmm4
	mulsd   %xmm2, %xmm4
	movsd   (%r11, %rdi, 8), %xmm5
	addsd   %xmm4, %xmm5
	movsd   %xmm5, (%r11, %rdi, 8)
	addq    $1, %rdi
	jmp     .Ls2_tail_loop

.Ls2_next_row:
	addq    $1, %rax
	jmp     .Ls2_row

	# ========================================
	# Step 3: x += z
	# ========================================
.Ls3_start:
	movq    %r13, %rcx
	andq    $-4, %rcx
	movq    $0, %rdi

.Ls3_vec:
	cmpq    %rcx, %rdi
	jge     .Ls3_tail
	vmovupd (%r12, %rdi, 8), %ymm4
	vaddpd  (%r11, %rdi, 8), %ymm4, %ymm4
	vmovupd %ymm4, (%r11, %rdi, 8)
	addq    $4, %rdi
	jmp     .Ls3_vec

.Ls3_tail:
	cmpq    %r13, %rcx
	je      .Ls4_start
	movq    %rcx, %rdi

.Ls3_tail_loop:
	cmpq    %r13, %rdi
	jge     .Ls4_start
	movsd   (%r12, %rdi, 8), %xmm4
	movsd   (%r11, %rdi, 8), %xmm5
	addsd   %xmm4, %xmm5
	movsd   %xmm5, (%r11, %rdi, 8)
	addq    $1, %rdi
	jmp     .Ls3_tail_loop

	# ========================================
	# Step 4: w += alpha * A * x
	# ========================================
.Ls4_start:
	# alpha is in xmm0
	movq    $0, %rax

.Ls4_row:
	cmpq    %r13, %rax
	jge     .Lepilogue

	movq    %rax, %r12
	imulq   %r13, %r12
	shlq    $3, %r12
	addq    %rsi, %r12

	movq    %r13, %rcx
	andq    $-4, %rcx
	vxorpd  %ymm4, %ymm4, %ymm4
	movq    $0, %rdi

.Ls4_dot_vec:
	cmpq    %rcx, %rdi
	jge     .Ls4_dot_tail
	vmovupd (%r12, %rdi, 8), %ymm5
	vmovupd (%r11, %rdi, 8), %ymm6
	vmulpd  %ymm5, %ymm6, %ymm6
	vaddpd  %ymm6, %ymm4, %ymm4
	addq    $4, %rdi
	jmp     .Ls4_dot_vec

.Ls4_dot_tail:
	# Reduce ymm4 [a, b, c, d] to scalar sum
	vperm2f128 $0x01, %ymm4, %ymm5    # ymm5 = [c, d, a, b]
	vaddpd  %ymm5, %ymm4, %ymm4       # ymm4 = [a+c, b+d, a+c, b+d]
	vextractf128 $0, %ymm4, %xmm4     # xmm4 = [a+c, b+d]
	vpermilpd $0x01, %xmm4, %xmm5     # xmm5 = [b+d, a+c]
	vaddsd  %xmm5, %xmm4, %xmm4       # xmm4.low = a+c+b+d

	cmpq    %r13, %rcx
	je      .Ls4_wupdate
	movq    %rcx, %rdi

.Ls4_dot_tail_loop:
	cmpq    %r13, %rdi
	jge     .Ls4_wupdate
	movsd   (%r12, %rdi, 8), %xmm5
	movsd   (%r11, %rdi, 8), %xmm6
	mulsd   %xmm6, %xmm5
	addsd   %xmm5, %xmm4
	addq    $1, %rdi
	jmp     .Ls4_dot_tail_loop

.Ls4_wupdate:
	mulsd   %xmm0, %xmm4
	movsd   (%r10, %rax, 8), %xmm5
	addsd   %xmm4, %xmm5
	movsd   %xmm5, (%r10, %rax, 8)

	addq    $1, %rax
	jmp     .Ls4_row

.Lepilogue:
	vzeroupper
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size gemver, .-gemver
