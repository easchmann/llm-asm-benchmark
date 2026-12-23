	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r10
	pushq %r11

	# Now stack: 0(%rsp)=r11, 8(%rsp)=r10, 16(%rsp)=r15, 24(%rsp)=r14,
	# 32(%rsp)=r13, 40(%rsp)=r12, 48(%rsp)=rbp, 56(%rsp)=rbx,
	# 64(%rsp)=D (arg 9), 72(%rsp)=C (arg 8), 80(%rsp)=B (arg 7)
	
	movq 64(%rsp), %r12    # D
	movq 72(%rsp), %r11    # C
	movq 80(%rsp), %r10    # B

	movq %rdi, %r13        # ni
	movq %rsi, %r14        # nj
	movq %rdx, %r15        # nk
	movq %rcx, %r9         # nl

	vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

	# PHASE 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
	movq $0, %rbx
.Lp1_i:
	cmpq %r13, %rbx
	je .Lp1_done

	# rsi = &tmp[i][0]
	movq %rbx, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rsi

	# rdi = &A[i][0]
	movq %rbx, %rax
	imulq %r15, %rax
	shlq $3, %rax
	leaq (%r9, %rax), %rdi

	# Zero tmp row
	vpxor %ymm0, %ymm0, %ymm0
	movq %r14, %rax
	andq $-4, %rax
.Lp1_zv:
	testq %rax, %rax
	je .Lp1_zv_done
	vmovupd %ymm0, 0(%rsi)
	addq $32, %rsi
	subq $4, %rax
	jmp .Lp1_zv
.Lp1_zv_done:
	movq %r14, %rax
	andq $-4, %rax
	movq %r14, %rcx
	subq %rax, %rcx
.Lp1_zs:
	testq %rcx, %rcx
	je .Lp1_k0
	movq $0, 0(%rsi)
	addq $8, %rsi
	decq %rcx
	jmp .Lp1_zs

.Lp1_k0:
	movq $0, %rbp
.Lp1_k:
	cmpq %r15, %rbp
	je .Lp1_ni

	# s = alpha * A[i][k]
	movq %rbp, %rdx
	shlq $3, %rdx
	leaq (%rdi, %rdx), %rdx   # rdx = &A[i][k]
	vmovsd 0(%rdx), %xmm2
	vmulsd %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2

	# rax = &B[k][0]
	movq %rbp, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq (%r10, %rax), %rax

	# Reset rsi = &tmp[i][0]
	movq %rbx, %rdx
	imulq %r14, %rdx
	shlq $3, %rdx
	leaq (%r8, %rdx), %rsi

	# Vector
	movq %r14, %rcx
	andq $-4, %rcx
.Lp1_iv:
	testq %rcx, %rcx
	je .Lp1_iv_done
	vmulpd 0(%rax), %ymm2, %ymm3
	vaddpd 0(%rsi), %ymm3, %ymm3
	vmovupd %ymm3, 0(%rsi)
	addq $32, %rsi
	addq $32, %rax
	subq $4, %rcx
	jmp .Lp1_iv
.Lp1_iv_done:
	movq %r14, %rdx
	andq $-4, %rdx
	movq %r14, %rcx
	subq %rdx, %rcx
.Lp1_is:
	testq %rcx, %rcx
	je .Lp1_kn
	vmulsd 0(%rax), %xmm2, %xmm3
	vaddsd 0(%rsi), %xmm3, %xmm3
	vmovsd %xmm3, 0(%rsi)
	addq $8, %rsi
	addq $8, %rax
	decq %rcx
	jmp .Lp1_is

.Lp1_kn:
	incq %rbp
	jmp .Lp1_k

.Lp1_ni:
	incq %rbx
	jmp .Lp1_i

.Lp1_done:
	# PHASE 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
	movq $0, %rbx
.Lp2_i:
	cmpq %r13, %rbx
	je .Lp2_done

	# rsi = &D[i][0]
	movq %rbx, %rax
	imulq %r9, %rax
	shlq $3, %rax
	leaq (%r12, %rax), %rsi

	# rdx = &tmp[i][0]
	movq %rbx, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rdx

	# Scale D[i] by beta
	movq %r9, %rax
	andq $-4, %rax
.Lp2_sv:
	testq %rax, %rax
	je .Lp2_sv_done
	vmulpd 0(%rsi), %ymm1, %ymm3
	vmovupd %ymm3, 0(%rsi)
	addq $32, %rsi
	subq $4, %rax
	jmp .Lp2_sv
.Lp2_sv_done:
	movq %r9, %rax
	andq $-4, %rax
	movq %r9, %rcx
	subq %rax, %rcx
.Lp2_ss:
	testq %rcx, %rcx
	je .Lp2_j0
	vmulsd 0(%rsi), %xmm1, %xmm3
	vmovsd %xmm3, 0(%rsi)
	addq $8, %rsi
	decq %rcx
	jmp .Lp2_ss

.Lp2_j0:
	movq $0, %rbp
.Lp2_j:
	cmpq %r14, %rbp
	je .Lp2_ni

	# s = tmp[i][rbp]
	movq %rbp, %rax
	shlq $3, %rax
	leaq (%rdx, %rax), %rax
	vmovsd 0(%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# r9 is nl, need temp register for C row pointer
	# Use rax for C row pointer
	movq %rbp, %rax
	imulq %r9, %rax
	shlq $3, %rax
	leaq (%r11, %rax), %rax   # rax = &C[rbp][0]

	# Reset rsi = &D[i][0]
	movq %rbx, %rcx
	imulq %r9, %rcx
	shlq $3, %rcx
	leaq (%r12, %rcx), %rsi

	# Vector
	movq %r9, %rcx
	andq $-4, %rcx
.Lp2_iv:
	testq %rcx, %rcx
	je .Lp2_iv_done
	vmulpd 0(%rax), %ymm2, %ymm3
	vaddpd 0(%rsi), %ymm3, %ymm3
	vmovupd %ymm3, 0(%rsi)
	addq $32, %rsi
	addq $32, %rax
	subq $4, %rcx
	jmp .Lp2_iv
.Lp2_iv_done:
	movq %r9, %rcx
	andq $-4, %rcx
	movq %r9, %rdx
	subq %rcx, %rdx
.Lp2_is:
	testq %rdx, %rdx
	je .Lp2_jn
	vmulsd 0(%rax), %xmm2, %xmm3
	vaddsd 0(%rsi), %xmm3, %xmm3
	vmovsd %xmm3, 0(%rsi)
	addq $8, %rsi
	addq $8, %rax
	decq %rdx
	jmp .Lp2_is

.Lp2_jn:
	incq %rbp
	jmp .Lp2_j

.Lp2_ni:
	incq %rbx
	jmp .Lp2_i

.Lp2_done:
	vzeroupper
	popq %r11
	popq %r10
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size mm2, .-mm2
