	.text
	.globl mm2
	.type mm2, @function
	.p2align 4

mm2:
	# Prologue
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Stack layout after pushes:
	# rsp+0:  r15
	# rsp+8:  r14
	# rsp+16: r13
	# rsp+24: r12
	# rsp+32: rbp
	# rsp+40: rbx
	# rsp+48: return address
	# rsp+56: B (7th arg)
	# rsp+64: C (8th arg)
	# rsp+72: D (9th arg)

	# Load B, C, D from stack
	movq 56(%rsp), %r10   # B
	movq 64(%rsp), %r11   # C
	movq 72(%rsp), %r12   # D

	# Arguments:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl
	# r8 = tmp, r9 = A
	# xmm0 = alpha, xmm1 = beta

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

	# Phase 1: tmp = alpha * A * B
	# tmp is ni x nj, A is ni x nk, B is nk x nj
	movq $0, %rbx          # i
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
	movq %rsi, %rcx
	andq $-4, %rcx         # rcx = nj & ~3 (vector part length in elements)
	movq %r13, %rax        # rax = &tmp[i][0]
	movq %rcx, %r15        # r15 = count of 4-element chunks
	shrq $2, %r15
	vxorps %ymm4, %ymm4, %ymm4
.Lz1v:
	testq %r15, %r15
	jle .Lz1vd
	vmovups %ymm4, 0(%rax)
	addq $32, %rax
	decq %r15
	jmp .Lz1v
.Lz1vd:

	# Scalar tail
	movq %rsi, %rcx        # rcx = nj
	andq $-4, %rcx         # rcx = nj & ~3
	subq %rcx, %rsi        # Wait, we need tail count. Let me re-do.
	# Actually:
	movq %rsi, %rcx        # rcx = nj
	movq %rsi, %r15        # r15 = nj
	andq $-4, %r15         # r15 = nj & ~3
	subq %r15, %rcx        # rcx = nj - (nj & ~3) = tail count
	# rax is at start of tail
	movq %r13, %rax
	movq %r15, %r15
	shlq $3, %r15
	addq %rax, %rax        # rax = &tmp[i][0] + (nj&~3)*8
.Lz1s:
	testq %rcx, %rcx
	jle .Lz1sd
	vxorps %xmm4, %xmm4, %xmm4
	vmovsd %xmm4, 0(%rax)
	addq $8, %rax
	decq %rcx
	jmp .Lz1s
.Lz1sd:

	# k-loop: for k = 0 to nk-1
	movq $0, %rbp          # k
.Lp1k:
	cmpq %rdx, %rbp
	jge .Lp1kd

	# s = alpha * A[i][k]
	movq %rbp, %rax
	shlq $3, %rax
	addq %r14, %rax
	movsd 0(%rax), %xmm5
	vmulsd %xmm2, %xmm5, %xmm5   # xmm5 = alpha * A[i][k]
	vbroadcastsd %xmm5, %ymm5    # ymm5 = broadcast of s

	# r15 = &B[k][0]
	movq %rbp, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r10, %rax
	movq %rax, %r15

	# Vector part: j from 0 to (nj & ~3)
	movq %r13, %rax        # rax = &tmp[i][0]
	movq %rsi, %rcx
	andq $-4, %rcx
	shrq $2, %rcx          # rcx = number of 4-element chunks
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

	# Scalar tail: j from (nj & ~3) to nj
	movq %rsi, %rcx
	andq $-4, %rcx         # rcx = nj & ~3
	movq %rsi, %r15
	subq %rcx, %r15        # r15 = tail count
	movq %r13, %rax
	movq %rcx, %rcx
	shlq $3, %rcx
	addq %rax, %rax        # rax = &tmp[i][nj & ~3]
.Lp1is:
	testq %r15, %r15
	jle .Lp1isd
	vmovsd 0(%rax), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	vaddsd 0(%rax), %xmm6, %xmm7
	movsd %xmm7, 0(%rax)
	addq $8, %rax
	decq %r15
	jmp .Lp1is
.Lp1isd:
	addq $1, %rbp
	jmp .Lp1k
.Lp1kd:
	addq $1, %rbx
	jmp .Lp1i
.Lp1done:

	# Phase 2: D = beta * D + tmp * C
	# D is ni x nl, tmp is ni x nj, C is nj x nl
	movq $0, %rbx          # i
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
	movq %rcx, %r15        # r15 = nl
	andq $-4, %r15         # r15 = nl & ~3
	movq %r14, %rax
	movq %r15, %rdx
	shrq $2, %rdx
.Ls2v:
	testq %rdx, %rdx
	jle .Ls2vd
	vmovups 0(%rax), %ymm6
	vmulps %ymm3, %ymm6, %ymm6
	vmovups %ymm6, 0(%rax)
	addq $32, %rax
	decq %rdx
	jmp .Ls2v
.Ls2vd:

	# Scalar tail
	movq %rcx, %rcx
	andq $-4, %rcx         # rcx = nl & ~3
	movq %rcx, %r15
	movq %rcx, %rcx
	movq %rcx, %r15
	andq $-4, %r15
	movq %rcx, %r15
	andq $-4, %r15
	movq %rcx, %rax
	movq %r15, %r15
	subq %r15, %rcx        # This is getting messy. Let me re-do.
	
	# Cleaner approach:
	movq %rcx, %r15        # r15 = nl
	andq $-4, %r15         # r15 = nl & ~3
	movq %rcx, %rcx
	movq %r15, %r15
	subq %r15, %rcx        # rcx = nl - (nl & ~3) = tail count
	movq %r14, %rax
	movq %r15, %r15
	shlq $3, %r15
	addq %rax, %rax        # rax = &D[i][nl & ~3]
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

	# j-loop: for j = 0 to nj-1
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

	# Vector part: l from 0 to (nl & ~3)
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

	# Scalar tail: l from (nl & ~3) to nl
	movq %rcx, %rax
	andq $-4, %rax         # rax = nl & ~3
	movq %rcx, %rcx
	movq %rax, %r15
	subq %rax, %rcx        # rcx = tail count
	movq %r14, %r15
	movq %rax, %rax
	shlq $3, %rax
	addq %r15, %r15        # r15 = &D[i][nl & ~3]
.Lp2js:
	testq %rcx, %rcx
	jle .Lp2jsd
	vmovsd 0(%r15), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	vaddsd 0(%r15), %xmm6, %xmm7
	movsd %xmm7, 0(%r15)
	addq $8, %r15
	decq %rcx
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
