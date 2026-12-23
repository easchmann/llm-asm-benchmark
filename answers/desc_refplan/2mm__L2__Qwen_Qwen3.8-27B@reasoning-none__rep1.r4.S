	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# rdi=ni rsi=nj rdx=nk rcx=nl r8=tmp r9=A xmm0=alpha xmm1=beta
	# 56(%rsp)=B 64(%rsp)=C 72(%rsp)=D

	movq	%rdi, %rbx		# ni
	movq	%rsi, %r12		# nj
	movq	%rdx, %r13		# nk
	movq	%rcx, %r14		# nl
	movq	%r8,  %r15		# tmp
	movq	%r9,  %r10		# A
	movq	56(%rsp), %r11	# B
	movq	64(%rsp), %r9	# C
	movq	72(%rsp), %r8	# D

	vbroadcastsd	%xmm0, %ymm0	# ymm0=alpha
	vbroadcastsd	%xmm1, %ymm1	# ymm1=beta

	# ===== Phase 1: tmp = alpha * A * B =====
	movq	$0, %rax
.Lp1_i:
	cmpq	%rbx, %rax
	je	.Lp1_done

	# rbp = &tmp[i][0], r14 = &A[i][0] (temporarily)
	movq	%rax, %rbp
	imulq	%r12, %rbp
	salq	$3, %rbp
	addq	%r15, %rbp

	movq	%rax, %r14
	imulq	%r13, %r14
	salq	$3, %r14
	addq	%r10, %r14		# r14=&A[i][0]

	# Zero tmp row
	movq	%r12, %rcx
	andq	$-4, %rcx
	jz	.Lz1_skip
	shr	$2, %rcx
	movq	%rbp, %rdx
	vpxor	%ymm2, %ymm2, %ymm2
.Lz1_vec:
	vmovupd	%ymm2, 0(%rdx)
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lz1_vec
.Lz1_skip:
	movq	%r12, %rax
	andq	$3, %rax
	jz	.Lz1_done
	movq	%r12, %rcx
	andq	$-4, %rcx
	salq	$3, %rcx
	addq	%rbp, %rcx
.Lz1_scal:
	vpxor	%ymm2, %ymm2, %ymm2
	vmovsd	%ymm2, 0(%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.Lz1_scal
.Lz1_done:

	# k-loop
	movq	$0, %rcx
.Lp1_k:
	cmpq	%r13, %rcx
	je	.Lp1_k_done

	# s = alpha * A[i][k]
	movq	%rcx, %rdx
	salq	$3, %rdx
	addq	%r14, %rdx
	vmovsd	0(%rdx), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# &B[k][0]
	movq	%rcx, %rdx
	imulq	%r12, %rdx
	salq	$3, %rdx
	addq	%r11, %rdx		# rdx=&B[k][0]

	# j vector loop
	movq	%r12, %rax
	andq	$-4, %rax
	jz	.Lj1_skip
	shr	$2, %rax
	movq	%rbp, %r10
.Lj1_vec:
	vmovupd	0(%rdx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, 0(%r10), %ymm3
	vmovupd	%ymm3, 0(%r10)
	addq	$32, %r10
	addq	$32, %rdx
	decq	%rax
	jnz	.Lj1_vec
.Lj1_skip:
	# j scalar loop
	movq	%r12, %rax
	andq	$3, %rax
	jz	.Lp1_k_next
.Lj1_scal:
	vmovsd	0(%rdx), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, 0(%r10), %xmm3
	vmovsd	%xmm3, 0(%r10)
	addq	$8, %r10
	addq	$8, %rdx
	decq	%rax
	jnz	.Lj1_scal
.Lp1_k_next:
	addq	$1, %rcx
	jmp	.Lp1_k
.Lp1_k_done:
	addq	$1, %rax
	jmp	.Lp1_i
.Lp1_done:

	# ===== Phase 2: D = beta * D + tmp * C =====
	# Save nl in r14 (it's still nl), use other regs for pointers
	movq	$0, %rax
.Lp2_i:
	cmpq	%rbx, %rax
	je	.Lp2_done

	# rbp=&tmp[i][0], r10=&D[i][0]
	movq	%rax, %rbp
	imulq	%r12, %rbp
	salq	$3, %rbp
	addq	%r15, %rbp

	movq	%rax, %r10
	imulq	%r14, %r10
	salq	$3, %r10
	addq	%r8, %r10		# r10=&D[i][0]

	# Scale D row by beta
	movq	%r14, %rcx
	andq	$-4, %rcx
	jz	.Lz2_skip
	shr	$2, %rcx
	movq	%r10, %rdx
.Lz2_vec:
	vmulpd	%ymm1, 0(%rdx), %ymm2
	vmovupd	%ymm2, 0(%rdx)
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lz2_vec
.Lz2_skip:
	movq	%r14, %rax
	andq	$3, %rax
	jz	.Lz2_done
	movq	%r14, %rcx
	andq	$-4, %rcx
	salq	$3, %rcx
	addq	%r10, %rcx
.Lz2_scal:
	vmulsd	%xmm1, 0(%rcx), %xmm2
	vmovsd	%xmm2, 0(%rcx)
	addq	$8, %rcx
	decq	%rax
	jnz	.Lz2_scal
.Lz2_done:

	# j-loop
	movq	$0, %rcx
.Lp2_j:
	cmpq	%r12, %rcx
	je	.Lp2_j_done

	# broadcast tmp[i][j]
	movq	%rcx, %rdx
	salq	$3, %rdx
	addq	%rbp, %rdx
	vmovsd	0(%rdx), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# &C[j][0]
	movq	%rcx, %rdx
	imulq	%r14, %rdx
	salq	$3, %rdx
	addq	%r9, %rdx		# rdx=&C[j][0]

	# l vector loop
	movq	%r14, %rax
	andq	$-4, %rax
	jz	.Ll2_skip
	shr	$2, %rax
	movq	%r10, %r11
.Ll2_vec:
	vmovupd	0(%rdx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, 0(%r11), %ymm3
	vmovupd	%ymm3, 0(%r11)
	addq	$32, %r11
	addq	$32, %rdx
	decq	%rax
	jnz	.Ll2_vec
.Ll2_skip:
	# l scalar loop
	movq	%r14, %rax
	andq	$3, %rax
	jz	.Lp2_j_next
.Ll2_scal:
	vmovsd	0(%rdx), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, 0(%r11), %xmm3
	vmovsd	%xmm3, 0(%r11)
	addq	$8, %r11
	addq	$8, %rdx
	decq	%rax
	jnz	.Ll2_scal
.Lp2_j_next:
	addq	$1, %rcx
	jmp	.Lp2_j
.Lp2_j_done:
	addq	$1, %rax
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popl	%r11
	popl	%r10
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	popl	%rbx
	ret
	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
