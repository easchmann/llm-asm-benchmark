	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		# B
	movq	64(%rsp), %r11		# C
	movq	72(%rsp), %r12		# D

	# ---------------- Phase 1: tmp = alpha * A * B ----------------
	movq	%r9, %r14		# r14 = &A[0][0] (A no longer needed in r9)
	movq	%rsi, %r9
	andq	$-4, %r9		# r9 = nj & -4
	movq	%r8, %r13		# r13 = &tmp[0][0]
	xorl	%ebx, %ebx		# i = 0
.p1_i:
	cmpq	%rbx, %rdi
	jle	.p1_done

	# zero the tmp row
	xorl	%eax, %eax		# j = 0
	vxorpd	%ymm4, %ymm4, %ymm4
.p1_zv:
	cmpq	%r9, %rax
	jge	.p1_zt
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.p1_zv
.p1_zt:
	cmpq	%rsi, %rax
	jge	.p1_zdone
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.p1_zt
.p1_zdone:

	# for k in [0, nk): tmp[i][:] += alpha*A[i][k] * B[k][:]
	xorl	%ebp, %ebp		# k = 0
	movq	%r10, %r15		# r15 = &B[0][0]
.p1_k:
	cmpq	%rbp, %rdx
	jle	.p1_kdone
	vmovsd	(%r14,%rbp,8), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6	# s = alpha * A[i][k]
	vbroadcastsd %xmm6, %ymm2
	xorl	%eax, %eax		# j = 0
.p1_jv:
	cmpq	%r9, %rax
	jge	.p1_jt
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r13,%rax,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.p1_jv
.p1_jt:
	cmpq	%rsi, %rax
	jge	.p1_jdone
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r13,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.p1_jt
.p1_jdone:
	leaq	(%r15,%rsi,8), %r15	# next row of B
	incq	%rbp
	jmp	.p1_k
.p1_kdone:
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rdx,8), %r14	# next row of A
	incq	%rbx
	jmp	.p1_i
.p1_done:

	# ---------------- Phase 2: D = beta * D + tmp * C ----------------
	vbroadcastsd %xmm1, %ymm3	# beta broadcast
	movq	%rcx, %r9
	andq	$-4, %r9		# r9 = nl & -4
	movq	%r8, %r13		# r13 = &tmp[0][0]
	movq	%r12, %r14		# r14 = &D[0][0]
	xorl	%ebx, %ebx		# i = 0
.p2_i:
	cmpq	%rbx, %rdi
	jle	.p2_done

	# scale D row by beta
	xorl	%eax, %eax		# l = 0
.p2_sv:
	cmpq	%r9, %rax
	jge	.p2_st
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.p2_sv
.p2_st:
	cmpq	%rcx, %rax
	jge	.p2_sdone
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.p2_st
.p2_sdone:

	# for j in [0, nj): D[i][:] += tmp[i][j] * C[j][:]
	xorl	%ebp, %ebp		# j = 0
	movq	%r11, %r15		# r15 = &C[0][0]
.p2_j:
	cmpq	%rbp, %rsi
	jle	.p2_jdone
	vbroadcastsd (%r13,%rbp,8), %ymm2
	xorl	%eax, %eax		# l = 0
.p2_lv:
	cmpq	%r9, %rax
	jge	.p2_lt
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r14,%rax,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.p2_lv
.p2_lt:
	cmpq	%rcx, %rax
	jge	.p2_ldone
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r14,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.p2_lt
.p2_ldone:
	leaq	(%r15,%rcx,8), %r15	# next row of C
	incq	%rbp
	jmp	.p2_j
.p2_jdone:
	leaq	(%r13,%rsi,8), %r13	# next row of tmp
	leaq	(%r14,%rcx,8), %r14	# next row of D
	incq	%rbx
	jmp	.p2_i
.p2_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
