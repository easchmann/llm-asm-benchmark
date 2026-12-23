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

	movq 56(%rsp), %r10
	movq 64(%rsp), %r11
	movq 72(%rsp), %r12

	vbroadcastsd %xmm0, %ymm2
	vbroadcastsd %xmm1, %ymm3

	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9, B=r10, C=r11, D=r12

	# Phase 1: tmp = alpha * A * B
	movq $0, %rbx
.Lp1i:
	cmpq %rdi, %rbx
	jge .Lp1done

	# r13 = &tmp[i][0]
	movq %rbx, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r8, %rax
	movq %rax, %r13

	# r14 = &A[i][0]
	movq %rbx, %rax
	imulq %rdx, %rax
	shlq $3, %rax
	addq %r9, %rax
	movq %rax, %r14

	# Zero out tmp[i][0..nj-1]
	movq %rsi, %r15
	andq $-4, %r15
	movq %r13, %rax
	vxorps %ymm4, %ymm4, %ymm4
	movq %r15, %rcx
	shrq $2, %rcx
.Lz1v:
	testq %rcx, %rcx
	jle .Lz1vd
	vmovups %ymm4, 0(%rax)
	addq $32, %rax
	decq %rcx
	jmp .Lz1v
.Lz1vd:
	movq %rsi, %rcx
	subq %r15, %rcx
.Lz1s:
	testq %rcx, %rcx
	jle .Lz1sd
	movsd %xmm4, 0(%rax)
	addq $8, %rax
	decq %rcx
	jmp .Lz1s
.Lz1sd:

	# k-loop: tmp[i][j] += alpha * A[i][k] * B[k][j]
	movq $0, %rbp
.Lp1k:
	cmpq %rdx, %rbp
	jge .Lp1kd

	# s = alpha * A[i][k]
	movq %rbp, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd 0(%rax), %xmm5
	vmulps %ymm2, %ymm5, %ymm5
	vbroadcastsd %xmm5, %ymm5

	# r15 = &B[k][0]
	movq %rbp, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r10, %rax
	movq %rax, %r15

	# Vector part: j from 0 to (nj & -4)
	movq %r13, %rax
	movq %rsi, %rcx
	andq $-4, %rcx
	shrq $2, %rcx
.Lp1iv:
	testq %rcx, %rcx
	jle .Lp1ivd
	vmovups 0(%r15), %ymm6
	vmulps %ymm5, %ymm6, %ymm6
	vaddps 0(%rax), %ymm6, %ymm7
	vmovups %ymm7, 0(%rax)
	addq $32, %rax
	addq $32, %r15
	decq %rcx
	jmp .Lp1iv
.Lp1ivd:
	# Scalar tail: j from (nj & -4) to nj
	movq %rsi, %rcx
	andq $-4, %rcx
	movq %rsi, %rax
	subq %rcx, %rax
.Lp1is:
	testq %rax, %rax
	jle .Lp1isd
	vmovsd 0(%r15), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	vaddsd 0(%rax), %xmm6, %xmm7
	movsd %xmm7, 0(%rax)
	addq $8, %rax
	addq $8, %r15
	decq %rax
	jmp .Lp1is
.Lp1isd:
	addq $1, %rbp
	jmp .Lp1k
.Lp1kd:
	addq $1, %rbx
	jmp .Lp1i
.Lp1done:

	# Phase 2: D = beta * D + tmp * C
	movq $0, %rbx
.Lp2i:
	cmpq %rdi, %rbx
	jge .Lp2done

	# r13 = &tmp[i][0]
	movq %rbx, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r8, %rax
	movq %rax, %r13

	# r14 = &D[i][0]
	movq %rbx, %rax
	imulq %rcx, %rax
	shlq $3, %rax
	addq %r12, %rax
	movq %rax, %r14

	# Scale D[i] by beta
	movq %rcx, %r15
	andq $-4, %r15
	movq %r14, %rax
	movq %r15, %rcx
	shrq $2, %rcx
.Ls2v:
	testq %rcx, %rcx
	jle .Ls2vd
	vmovups 0(%rax), %ymm6
	vmulps %ymm3, %ymm6, %ymm6
	vmovups %ymm6, 0(%rax)
	addq $32, %rax
	decq %rcx
	jmp .Ls2v
.Ls2vd:
	movq %rcx, %rax
	andq $-4, %rax
	movq %rcx, %rcx
	subq %rax, %rcx
.Ls2s:
	testq %rcx, %rcx
	jle .Ls2sd
	vmovsd 0(%rax), %xmm6
	vmulsd %xmm3, %xmm6, %xmm6
	movsd %xmm6, 0(%rax)
	addq $8, %rax
	decq %rcx
	jmp .Ls2s
.Ls2sd:

	# j-loop: D[i][l] += tmp[i][j] * C[j][l]
	movq $0, %rbp
.Lp2j:
	cmpq %rsi, %rbp
	jge .Lp2jd

	# r15 = &C[j][0]
	movq %rbp, %rax
	imulq %rcx, %rax
	shlq $3, %rax
	addq %r11, %rax
	movq %rax, %r15

	# s = tmp[i][j]
	movq %rbp, %rax
	shlq $3, %rax
	addq %r13, %rax
	movsd 0(%rax), %xmm5
	vbroadcastsd %xmm5, %ymm5

	# Vector part: l from 0 to (nl & -4)
	movq %r14, %rax
	movq %rcx, %rcx
	andq $-4, %rcx
	shrq $2, %rcx
.Lp2jv:
	testq %rcx, %rcx
	jle .Lp2jvd
	vmovups 0(%r15), %ymm6
	vmulps %ymm5, %ymm6, %ymm6
	vaddps 0(%rax), %ymm6, %ymm7
	vmovups %ymm7, 0(%rax)
	addq $32, %rax
	addq $32, %r15
	decq %rcx
	jmp .Lp2jv
.Lp2jvd:
	# Scalar tail: l from (nl & -4) to nl
	movq %rcx, %rcx
	andq $-4, %rcx
	movq %rcx, %rax
	subq %rcx, %rax
.Lp2js:
	testq %rax, %rax
	jle .Lp2jsd
	vmovsd 0(%r15), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	vaddsd 0(%rax), %xmm6, %xmm7
	movsd %xmm7, 0(%rax)
	addq $8, %rax
	addq $8, %r15
	decq %rax
	jmp .Lp2js
.Lp2jsd:
	addq $1, %rbp
	jmp .Lp2j
.Lp2jd:
	addq $1, %rbx
	jmp .Lp2i
.Lp2done:

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size mm2, .-mm2
