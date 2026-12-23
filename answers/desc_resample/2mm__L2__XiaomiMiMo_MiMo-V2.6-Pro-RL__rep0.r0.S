	.file	"mm2.S"

	.text
	.globl	mm2
	.type	mm2, @function

mm2:
	# ---------------------------------------------------------------
	#  Prologue
	# ---------------------------------------------------------------
	subq	$16, %rsp
	vmovsd	%xmm0, (%rsp)		# alpha
	vmovsd	%xmm1, 8(%rsp)		# beta
	vbroadcastsd	(%rsp), %ymm11		# alpha, 4 lanes
	vbroadcastsd	8(%rsp), %ymm12		# beta,  4 lanes

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	72(%rsp), %r10		# tmp
	movq	80(%rsp), %rbx		# A
	movq	88(%rsp), %rbp		# B
	movq	104(%rsp), %r9		# D
	# 96(%rsp) holds C, fetched in phase 2

	# ===============================================================
	#  Phase 1 :   tmp = alpha * (A*B)
	#   rsi = pointer to current 2-row block of A
	#   rdx = pointer to current 2-row block of tmp
	#   rdi = number of 2-row blocks
	# ===============================================================
	movq	%rbx, %rsi
	movq	%r10, %rdx
	movq	%r12, %rdi
	shrq	$1, %rdi
	testq	%rdi, %rdi
	jz	.Lmm2_p1_odd

.Lmm2_p1_pair:
	xorl	%ecx, %ecx		# current column (elements)

.Lmm2_p1_pair_j:
	leaq	4(%rcx), %rax
	cmpq	%r13, %rax
	ja	.Lmm2_p1_pair_tail

	movq	%rsi, %r11		# -> A[i0][0]
	leaq	(%rbp,%rcx,8), %r8	# -> B[0][jb]
	movq	%r14, %rax
	shrq	$1, %rax		# number of k pairs
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	testq	%rax, %rax
	jz	.Lmm2_p1_pair_k1

.Lmm2_p1_pair_k2:
	vmovupd	(%r8), %ymm3		# B[k][jb..jb+3]
	vmovupd	(%r8,%r13,8), %ymm4	# B[k+1][jb..jb+3]
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vbroadcastsd	(%r11,%r14,8), %ymm7
	vbroadcastsd	8(%r11,%r14,8), %ymm8
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm1, %ymm1
	addq	$16, %r11
	leaq	(%r8,%r13,8), %r8
	leaq	(%r8,%r13,8), %r8
	decq	%rax
	jnz	.Lmm2_p1_pair_k2

.Lmm2_p1_pair_k1:
	testq	$1, %r14
	jz	.Lmm2_p1_pair_store
	vmovupd	(%r8), %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vbroadcastsd	(%r11,%r14,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

.Lmm2_p1_pair_store:
	vmulpd	%ymm0, %ymm11, %ymm0
	vmulpd	%ymm1, %ymm11, %ymm1
	vmovupd	%ymm0, (%rdx,%rcx,8)
	leaq	(%rdx,%rcx,8), %rax
	vmovupd	%ymm1, (%rax,%r13,8)
	addq	$4, %rcx
	jmp	.Lmm2_p1_pair_j

.Lmm2_p1_pair_tail:
	movq	%r13, %rax
	subq	%rcx, %rax		# columns left (1..3)
	testq	%rax, %rax
	jz	.Lmm2_p1_pair_next
	leaq	.Lmm2_masks(%rip), %r8
	leaq	(%rax,%rax,3), %r11
	vmovupd	(%r8,%r11,8), %ymm10

	movq	%rsi, %r11
	leaq	(%rbp,%rcx,8), %r8
	movq	%r14, %rax
	shrq	$1, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	testq	%rax, %rax
	jz	.Lmm2_p1_pair_tail_k1

.Lmm2_p1_pair_tail_k2:
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vmaskmovpd	(%r8,%r13,8), %ymm10, %ymm4
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vbroadcastsd	(%r11,%r14,8), %ymm7
	vbroadcastsd	8(%r11,%r14,8), %ymm8
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm1, %ymm1
	addq	$16, %r11
	leaq	(%r8,%r13,8), %r8
	leaq	(%r8,%r13,8), %r8
	decq	%rax
	jnz	.Lmm2_p1_pair_tail_k2

.Lmm2_p1_pair_tail_k1:
	testq	$1, %r14
	jz	.Lmm2_p1_pair_tail_store
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vbroadcastsd	(%r11,%r14,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

.Lmm2_p1_pair_tail_store:
	vmulpd	%ymm0, %ymm11, %ymm0
	vmulpd	%ymm1, %ymm11, %ymm1
	vmaskmovpd	%ymm0, %ymm10, (%rdx,%rcx,8)
	leaq	(%rdx,%rcx,8), %rax
	vmaskmovpd	%ymm1, %ymm10, (%rax,%r13,8)

.Lmm2_p1_pair_next:
	leaq	(%rsi,%r14,8), %rsi
	leaq	(%rsi,%r14,8), %rsi
	leaq	(%rdx,%r13,8), %rdx
	leaq	(%rdx,%r13,8), %rdx
	decq	%rdi
	jnz	.Lmm2_p1_pair

.Lmm2_p1_odd:
	testb	$1, %r12b
	jz	.Lmm2_p2_begin

	xorl	%ecx, %ecx

.Lmm2_p1_odd_j:
	leaq	4(%rcx), %rax
	cmpq	%r13, %rax
	ja	.Lmm2_p1_odd_tail

	movq	%rsi, %r11
	leaq	(%rbp,%rcx,8), %r8
	movq	%r14, %rax
	shrq	$1, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
	testq	%rax, %rax
	jz	.Lmm2_p1_odd_k1

.Lmm2_p1_odd_k2:
	vmovupd	(%r8), %ymm3
	vmovupd	(%r8,%r13,8), %ymm4
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$16, %r11
	leaq	(%r8,%r13,8), %r8
	leaq	(%r8,%r13,8), %r8
	decq	%rax
	jnz	.Lmm2_p1_odd_k2

.Lmm2_p1_odd_k1:
	testq	$1, %r14
	jz	.Lmm2_p1_odd_store
	vmovupd	(%r8), %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

.Lmm2_p1_odd_store:
	vmulpd	%ymm0, %ymm11, %ymm0
	vmovupd	%ymm0, (%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lmm2_p1_odd_j

.Lmm2_p1_odd_tail:
	movq	%r13, %rax
	subq	%rcx, %rax
	testq	%rax, %rax
	jz	.Lmm2_p2_begin
	leaq	.Lmm2_masks(%rip), %r8
	leaq	(%rax,%rax,3), %r11
	vmovupd	(%r8,%r11,8), %ymm10

	movq	%rsi, %r11
	leaq	(%rbp,%rcx,8), %r8
	movq	%r14, %rax
	shrq	$1, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
	testq	%rax, %rax
	jz	.Lmm2_p1_odd_tail_k1

.Lmm2_p1_odd_tail_k2:
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vmaskmovpd	(%r8,%r13,8), %ymm10, %ymm4
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$16, %r11
	leaq	(%r8,%r13,8), %r8
	leaq	(%r8,%r13,8), %r8
	decq	%rax
	jnz	.Lmm2_p1_odd_tail_k2

.Lmm2_p1_odd_tail_k1:
	testq	$1, %r14
	jz	.Lmm2_p1_odd_tail_store
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

.Lmm2_p1_odd_tail_store:
	vmulpd	%ymm0, %ymm11, %ymm0
	vmaskmovpd	%ymm0, %ymm10, (%rdx,%rcx,8)

	# ===============================================================
	#  Phase 2 :   D = (tmp*C) + beta*D
	#   rsi = pointer to current 2-row block of tmp
	#   rdx = pointer to current 2-row block of D
	#   rbx = C
	# ===============================================================
.Lmm2_p2_begin:
	movq	96(%rsp), %rbx		# C
	movq	%r10, %rsi
	movq	%r9, %rdx
	movq	%r12, %rdi
	shrq	$1, %rdi
	testq	%rdi, %rdi
	jz	.Lmm2_p2_odd

.Lmm2_p2_pair:
	xorl	%ecx, %ecx		# current column of D (elements)

.Lmm2_p2_pair_l:
	leaq	4(%rcx), %rax
	cmpq	%r15, %rax
	ja	.Lmm2_p2_pair_tail

	movq	%rsi, %r11		# -> tmp[i0][0]
	leaq	(%rbx,%rcx,8), %r8	# -> C[0][l]
	movq	%r13, %rax
	shrq	$1, %rax		# number of j pairs
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	testq	%rax, %rax
	jz	.Lmm2_p2_pair_j1

.Lmm2_p2_pair_j2:
	vmovupd	(%r8), %ymm3		# C[j][l..l+3]
	vmovupd	(%r8,%r15,8), %ymm4	# C[j+1][l..l+3]
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vbroadcastsd	(%r11,%r13,8), %ymm7
	vbroadcastsd	8(%r11,%r13,8), %ymm8
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm1, %ymm1
	addq	$16, %r11
	leaq	(%r8,%r15,8), %r8
	leaq	(%r8,%r15,8), %r8
	decq	%rax
	jnz	.Lmm2_p2_pair_j2

.Lmm2_p2_pair_j1:
	testq	$1, %r13
	jz	.Lmm2_p2_pair_store
	vmovupd	(%r8), %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vbroadcastsd	(%r11,%r13,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

.Lmm2_p2_pair_store:
	vmovupd	(%rdx,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rcx,8)
	leaq	(%rdx,%rcx,8), %rax
	vmovupd	(%rax,%r15,8), %ymm2
	vmulpd	%ymm2, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rax,%r15,8)
	addq	$4, %rcx
	jmp	.Lmm2_p2_pair_l

.Lmm2_p2_pair_tail:
	movq	%r15, %rax
	subq	%rcx, %rax
	testq	%rax, %rax
	jz	.Lmm2_p2_pair_next
	leaq	.Lmm2_masks(%rip), %r8
	leaq	(%rax,%rax,3), %r11
	vmovupd	(%r8,%r11,8), %ymm10

	movq	%rsi, %r11
	leaq	(%rbx,%rcx,8), %r8
	movq	%r13, %rax
	shrq	$1, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	testq	%rax, %rax
	jz	.Lmm2_p2_pair_tail_j1

.Lmm2_p2_pair_tail_j2:
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vmaskmovpd	(%r8,%r15,8), %ymm10, %ymm4
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vbroadcastsd	(%r11,%r13,8), %ymm7
	vbroadcastsd	8(%r11,%r13,8), %ymm8
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	%ymm3, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm1, %ymm1
	addq	$16, %r11
	leaq	(%r8,%r15,8), %r8
	leaq	(%r8,%r15,8), %r8
	decq	%rax
	jnz	.Lmm2_p2_pair_tail_j2

.Lmm2_p2_pair_tail_j1:
	testq	$1, %r13
	jz	.Lmm2_p2_pair_tail_store
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vbroadcastsd	(%r11,%r13,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

.Lmm2_p2_pair_tail_store:
	vmaskmovpd	(%rdx,%rcx,8), %ymm10, %ymm2
	vmulpd	%ymm2, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmaskmovpd	%ymm0, %ymm10, (%rdx,%rcx,8)
	leaq	(%rdx,%rcx,8), %rax
	vmaskmovpd	(%rax,%r15,8), %ymm10, %ymm2
	vmulpd	%ymm2, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmaskmovpd	%ymm1, %ymm10, (%rax,%r15,8)

.Lmm2_p2_pair_next:
	leaq	(%rsi,%r13,8), %rsi
	leaq	(%rsi,%r13,8), %rsi
	leaq	(%rdx,%r15,8), %rdx
	leaq	(%rdx,%r15,8), %rdx
	decq	%rdi
	jnz	.Lmm2_p2_pair

.Lmm2_p2_odd:
	testb	$1, %r12b
	jz	.Lmm2_done

	xorl	%ecx, %ecx

.Lmm2_p2_odd_l:
	leaq	4(%rcx), %rax
	cmpq	%r15, %rax
	ja	.Lmm2_p2_odd_tail

	movq	%rsi, %r11
	leaq	(%rbx,%rcx,8), %r8
	movq	%r13, %rax
	shrq	$1, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
	testq	%rax, %rax
	jz	.Lmm2_p2_odd_j1

.Lmm2_p2_odd_j2:
	vmovupd	(%r8), %ymm3
	vmovupd	(%r8,%r15,8), %ymm4
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$16, %r11
	leaq	(%r8,%r15,8), %r8
	leaq	(%r8,%r15,8), %r8
	decq	%rax
	jnz	.Lmm2_p2_odd_j2

.Lmm2_p2_odd_j1:
	testq	$1, %r13
	jz	.Lmm2_p2_odd_store
	vmovupd	(%r8), %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

.Lmm2_p2_odd_store:
	vmovupd	(%rdx,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lmm2_p2_odd_l

.Lmm2_p2_odd_tail:
	movq	%r15, %rax
	subq	%rcx, %rax
	testq	%rax, %rax
	jz	.Lmm2_done
	leaq	.Lmm2_masks(%rip), %r8
	leaq	(%rax,%rax,3), %r11
	vmovupd	(%r8,%r11,8), %ymm10

	movq	%rsi, %r11
	leaq	(%rbx,%rcx,8), %r8
	movq	%r13, %rax
	shrq	$1, %rax
	vxorpd	%ymm0, %ymm0, %ymm0
	testq	%rax, %rax
	jz	.Lmm2_p2_odd_tail_j1

.Lmm2_p2_odd_tail_j2:
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vmaskmovpd	(%r8,%r15,8), %ymm10, %ymm4
	vbroadcastsd	(%r11), %ymm5
	vbroadcastsd	8(%r11), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	addq	$16, %r11
	leaq	(%r8,%r15,8), %r8
	leaq	(%r8,%r15,8), %r8
	decq	%rax
	jnz	.Lmm2_p2_odd_tail_j2

.Lmm2_p2_odd_tail_j1:
	testq	$1, %r13
	jz	.Lmm2_p2_odd_tail_store
	vmaskmovpd	(%r8), %ymm10, %ymm3
	vbroadcastsd	(%r11), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

.Lmm2_p2_odd_tail_store:
	vmaskmovpd	(%rdx,%rcx,8), %ymm10, %ymm2
	vmulpd	%ymm2, %ymm12, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmaskmovpd	%ymm0, %ymm10, (%rdx,%rcx,8)

	# ---------------------------------------------------------------
	#  Epilogue
	# ---------------------------------------------------------------
.Lmm2_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	addq	$16, %rsp
	ret

	.size	mm2, .-mm2

	.section	.rodata
	.align	32
.Lmm2_masks:
	.quad	0, 0, 0, 0			# unused entry 0
	.quad	-1, 0, 0, 0			# tail = 1
	.quad	-1, -1, 0, 0			# tail = 2
	.quad	-1, -1, -1, 0			# tail = 3

	.section	.note.GNU-stack,"",@progbits
