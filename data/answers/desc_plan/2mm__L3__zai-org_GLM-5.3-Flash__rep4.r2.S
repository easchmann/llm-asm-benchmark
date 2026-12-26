# mm2: D = beta*D + alpha*(A*B)*C, with tmp as scratch for alpha*(A*B).
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX2 + FMA (4 doubles/ymm).

# Arguments on entry:
#   ni -> rdi, nj -> rsi, nk -> rdx, nl -> rcx
#   alpha -> xmm0, beta -> xmm1
#   tmp -> r8, A -> r9
#   B -> [rsp+8], C -> [rsp+16], D -> [rsp+24]
# After 6 pushes (48 bytes): B -> [rsp+56], C -> [rsp+64], D -> [rsp+72]

	.text
	.globl mm2
mm2:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	movq	%rdi, %rbx		# rbx = ni
	movq	%rsi, %rbp		# rbp = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8,  %r14		# r14 = tmp base
	movq	%r9,  %r15		# r15 = A base

	movq	%rbp, %r8
	shlq	$3, %r8			# r8 = nj*8 (B/tmp row stride in bytes)

	vbroadcastsd %xmm0, %ymm2	# ymm2 = alpha broadcast

	# ---------------- Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
	movq	%r15, %rdi		# rdi = current A row base
	movq	%r14, %rsi		# rsi = current tmp row base
	xorl	%r9d, %r9d		# r9  = i
.Li1:
	movq	%rbp, %rax
	andq	$-4, %rax		# rax = njF (number of columns covered by full 4-blocks)
	shlq	$3, %rax
	movq	%rax, %r10		# r10 = limit bytes = njF*8
	xorl	%ecx, %ecx		# rcx = column block byte offset jb*8
	cmpq	%r10, %rcx
	jae	.Ltail1_i
.Lblk1:
	vpxor	%xmm6, %xmm6, %xmm6	# ymm6 accumulator = 0
	movq	56(%rsp), %r11		# B base
	addq	%rcx, %r11		# r11 = &B[k][jb..]
	movq	%rdi, %rdx		# rdx = &A[i][k]
	movq	%r12, %rax		# k counter
.Lk1:
	vbroadcastsd	(%rdx), %ymm4
	vfmadd231pd	(%r11), %ymm4, %ymm6
	addq	$8, %rdx
	addq	%r8, %r11		# next B row
	decq	%rax
	jne	.Lk1
	vmulpd	%ymm2, %ymm6, %ymm6	# scale by alpha
	vmovupd	%ymm6, (%rsi,%rcx)
	addq	$32, %rcx
	cmpq	%r10, %rcx
	jb	.Lblk1
.Ltail1_i:
	movq	%rbp, %rcx
	andq	$-4, %rcx
	shlq	$3, %rcx		# rcx = tail start byte offset = njF*8
	movq	%rbp, %rax
	shlq	$3, %rax		# rax = limit = nj*8
	cmpq	%rax, %rcx
	jae	.Lnext1
.Ltail1:
	vxorps	%xmm5, %xmm5, %xmm5	# scalar accumulator
	movq	%rdi, %rdx		# &A[i][k]
	movq	56(%rsp), %r11		# B base
	addq	%rcx, %r11		# &B[k][j]
	movq	%r12, %r10		# nk
.Ltk1:
	vmovsd	(%rdx), %xmm4
	vmulsd	(%r11), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	addq	$8, %rdx
	addq	%r8, %r11
	decq	%r10
	jne	.Ltk1
	vmulsd	%xmm0, %xmm5, %xmm5	# * alpha
	vmovsd	%xmm5, (%rsi,%rcx)
	addq	$8, %rcx
	cmpq	%rax, %rcx
	jb	.Ltail1
.Lnext1:
	lea	(%rdi,%r12,8), %rdi	# next A row
	addq	%r8, %rsi		# next tmp row
	incq	%r9
	cmpq	%rbx, %r9
	jb	.Li1

	# ---------------- Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
	movq	%r14, %rdi		# rdi = current tmp row base
	movq	72(%rsp), %r10		# D base
	movq	%r10, %rsi		# rsi = current D row base
	movq	64(%rsp), %r11		# r11 = C base
	movq	%r13, %r12
	shlq	$3, %r12		# r12 = nl*8 (C/D row stride in bytes)
	vbroadcastsd %xmm1, %ymm3	# ymm3 = beta broadcast
	xorl	%r9d, %r9d		# r9 = i
.Li2:
	movq	%r13, %rax
	andq	$-4, %rax		# rax = nlF
	shlq	$3, %rax
	movq	%rax, %r10		# r10 = limit bytes = nlF*8
	xorl	%ecx, %ecx		# rcx = column block byte offset lb*8
	cmpq	%r10, %rcx
	jae	.Ltail2_i
.Lblk2:
	vmovupd	(%rsi,%rcx), %ymm6
	vmulpd	%ymm3, %ymm6, %ymm6	# acc = beta * D[i][lb..]
	lea	(%r11,%rcx), %rax	# rax = &C[0][lb..]
	movq	%rdi, %rdx		# rdx = &tmp[i][j]
	movq	%rbp, %r8		# j counter = nj
.Lj2:
	vbroadcastsd	(%rdx), %ymm4
	vfmadd231pd	(%rax), %ymm4, %ymm6
	addq	$8, %rdx
	addq	%r12, %rax		# next C row
	decq	%r8
	jne	.Lj2
	vmovupd	%ymm6, (%rsi,%rcx)
	addq	$32, %rcx
	cmpq	%r10, %rcx
	jb	.Lblk2
.Ltail2_i:
	movq	%r13, %rcx
	andq	$-4, %rcx
	shlq	$3, %rcx		# rcx = tail start byte offset = nlF*8
	movq	%r13, %rax
	shlq	$3, %rax		# rax = limit = nl*8
	cmpq	%rax, %rcx
	jae	.Lnext2
.Ltail2:
	vmovsd	(%rsi,%rcx), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5	# * beta
	movq	%r11, %r10
	addq	%rcx, %r10		# &C[0][l]
	movq	%rdi, %rdx		# &tmp[i][j]
	movq	%rbp, %r8		# nj
.Ltj2:
	vmovsd	(%rdx), %xmm4
	vmulsd	(%r10), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	addq	$8, %rdx
	addq	%r12, %r10
	decq	%r8
	jne	.Ltj2
	vmovsd	%xmm5, (%rsi,%rcx)
	addq	$8, %rcx
	cmpq	%rax, %rcx
	jb	.Ltail2
.Lnext2:
	movq	%rbp, %rax
	shlq	$3, %rax
	lea	(%rdi,%rax), %rdi	# next tmp row (nj*8)
	addq	%r12, %rsi		# next D row (nl*8)
	incq	%r9
	cmpq	%rbx, %r9
	jb	.Li2

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
