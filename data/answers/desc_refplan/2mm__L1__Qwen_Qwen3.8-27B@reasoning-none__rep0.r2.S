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

	movq 72(%rsp), %r10    # B
	movq 80(%rsp), %r11    # C
	movq 88(%rsp), %r12    # D

	movq %rdi, %r13        # ni
	movq %rsi, %r14        # nj
	movq %rdx, %r15        # nk
	subq $8, %rsp
	movq %rcx, 0(%rsp)     # nl

	vbroadcastsd %xmm1, %ymm1   # ymm1 = beta

	# PHASE 1
	movq $0, %rbx
.Lp1_i:
	cmpq %r13, %rbx
	je .Lp1_done

	# rsi = &tmp[i][0], rdi = &A[i][0]
	movq %rbx, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rsi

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
	movq %r15, %rax
.Lp1_k:
	cmpq %rax, %rbp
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

	# rsi = &tmp[i][0] (need to reset, it advanced)
	# Recompute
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
	# PHASE 2
	movq $0, %rbx
.Lp2_i:
	cmpq %r13, %rbx
	je .Lp2_done

	movq %rbx, %rax
	movq 0(%rsp), %rcx
	imulq %rcx, %rax
	shlq $3, %rax
	leaq (%r12, %rax), %rsi    # rsi = &D[i][0]

	movq %rbx, %rax
	imulq %r14, %rax
	shlq $3, %rax
	leaq (%r8, %rax), %rdx     # rdx = &tmp[i][0]

	# Scale D[i] by beta
	movq 0(%rsp), %rax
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
	movq 0(%rsp), %rax
	andq $-4, %rax
	movq 0(%rsp), %rcx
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
	movq %r14, %rax
.Lp2_j:
	cmpq %rax, %rbp
	je .Lp2_ni

	# s = tmp[i][rbp]
	movq %rbp, %rax
	shlq $3, %rax
	leaq (%rdx, %rax), %rax
	vmovsd 0(%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# r9 = &C[rbp][0]
	movq %rbp, %rax
	movq 0(%rsp), %rcx
	imulq %rcx, %rax
	shlq $3, %rax
	leaq (%r11, %rax), %r9

	# Reset rsi = &D[i][0]
	movq %rbx, %rax
	movq 0(%rsp), %rcx
	imulq %rcx, %rax
	shlq $3, %rax
	leaq (%r12, %rax), %rsi

	# Vector
	movq 0(%rsp), %rcx
	andq $-4, %rcx
.Lp2_iv:
	testq %rcx, %rcx
	je .Lp2_iv_done
	vmulpd 0(%r9), %ymm2, %ymm3
	vaddpd 0(%rsi), %ymm3, %ymm3
	vmovupd %ymm3, 0(%rsi)
	addq $32, %rsi
	addq $32, %r9
	subq $4, %rcx
	jmp .Lp2_iv
.Lp2_iv_done:
	movq 0(%rsp), %rax
	andq $-4, %rax
	movq 0(%rsp), %rcx
	subq %rax, %rcx
.Lp2_is:
	testq %rcx, %rcx
	je .Lp2_jn
	vmulsd 0(%r9), %xmm2, %xmm3
	vaddsd 0(%rsi), %xmm3, %xmm3
	vmovsd %xmm3, 0(%rsi)
	addq $8, %rsi
	addq $8, %r9
	decq %rcx
	jmp .Lp2_is

.Lp2_jn:
	incq %rbp
	jmp .Lp2_j

.Lp2_ni:
	incq %rbx
	jmp .Lp2_i

.Lp2_done:
	vzeroupper
	addq $8, %rsp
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
