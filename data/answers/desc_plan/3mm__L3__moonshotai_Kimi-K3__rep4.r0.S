	.text
	.globl	mm3
	.type	mm3, @function

# ---------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV arrival: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
# stack at entry: 8=A 16=B 24=F 32=C 40=D 48=G
#
# Each of the three products uses row-streaming accumulation:
#   for each output row, for each inner index q:
#       dest[k] (+)= broadcast(scalar[q]) * src_row[k]
# The first q pass stores outright (no zeroing, never reads
# undefined G), remaining q passes accumulate.
#
# Persistent registers:
#   r12=ni r13=nj r14=nk r15=nl rbx=nm rbp=E
# Working registers (same roles in every pass):
#   r10=outer row count, r9=scalar-src row, r11=dest row,
#   rdi=scalar-src row stride(bytes), rsi=dest row length(bytes)
#   r8=scalar ptr, rdx=streamed src row, rcx=accum countdown,
#   rax=inner byte offset
# Red-zone slots: -8(%rsp)=rsi&-32, -16(%rsp)=rsi&-16
# ---------------------------------------------------------------

# STORE variant: dest[k] = ymm1 * src[k]
.macro MM3_KSTORE
	xorq	%rax, %rax
	cmpq	-8(%rsp), %rax
	jae	1f
0:	vmovupd	(%rdx,%rax), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax)
	addq	$32, %rax
	cmpq	-8(%rsp), %rax
	jb	0b
1:	cmpq	-16(%rsp), %rax
	jae	2f
	vmovupd	(%rdx,%rax), %xmm0
	vmulpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%r11,%rax)
	addq	$16, %rax
2:	cmpq	%rsi, %rax
	jae	3f
	vmovsd	(%rdx,%rax), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax)
3:
.endm

# ACCUM variant: dest[k] += ymm1 * src[k]
.macro MM3_KACCUM
	xorq	%rax, %rax
	cmpq	-8(%rsp), %rax
	jae	1f
0:	vmovupd	(%rdx,%rax), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r11,%rax), %ymm2
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax)
	addq	$32, %rax
	cmpq	-8(%rsp), %rax
	jb	0b
1:	cmpq	-16(%rsp), %rax
	jae	2f
	vmovupd	(%rdx,%rax), %xmm0
	vmulpd	%xmm1, %xmm0, %xmm0
	vmovupd	(%r11,%rax), %xmm2
	vaddpd	%xmm0, %xmm2, %xmm2
	vmovupd	%xmm2, (%r11,%rax)
	addq	$16, %rax
2:	cmpq	%rsi, %rax
	jae	3f
	vmovsd	(%rdx,%rax), %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r11,%rax), %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax)
3:
.endm

mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# stack args now: 56=A 64=B 72=F 80=C 88=D 96=G

	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8,  %rbx		# nm
	movq	%r9,  %rbp		# E

	# ---------------- Pass 1: E = A * B ----------------
	movq	56(%rsp), %r9		# A
	movq	%rbp, %r11		# E
	movq	%r14, %rdi
	shlq	$3, %rdi		# nk*8 (A row stride)
	movq	%r13, %rsi
	shlq	$3, %rsi		# nj*8 (E/B row bytes)
	movq	%r12, %r10		# ni rows
	movq	%rsi, %rax
	andq	$-32, %rax
	movq	%rax, -8(%rsp)
	movq	%rsi, %rax
	andq	$-16, %rax
	movq	%rax, -16(%rsp)
.L1_row:
	movq	64(%rsp), %rdx		# restart at B row 0
	movq	%r9, %r8
	vbroadcastsd (%r8), %ymm1
	MM3_KSTORE
	leaq	-1(%r14), %rcx		# nk-1 accum passes
	testq	%rcx, %rcx
	jz	.L1_next
.L1_acc:
	addq	$8, %r8
	addq	%rsi, %rdx
	vbroadcastsd (%r8), %ymm1
	MM3_KACCUM
	decq	%rcx
	jnz	.L1_acc
.L1_next:
	addq	%rdi, %r9
	addq	%rsi, %r11
	decq	%r10
	jnz	.L1_row

	# ---------------- Pass 2: F = C * D ----------------
	movq	80(%rsp), %r9		# C
	movq	72(%rsp), %r11		# F
	movq	%rbx, %rdi
	shlq	$3, %rdi		# nm*8 (C row stride)
	movq	%r15, %rsi
	shlq	$3, %rsi		# nl*8 (F/D row bytes)
	movq	%r13, %r10		# nj rows
	movq	%rsi, %rax
	andq	$-32, %rax
	movq	%rax, -8(%rsp)
	movq	%rsi, %rax
	andq	$-16, %rax
	movq	%rax, -16(%rsp)
.L2_row:
	movq	88(%rsp), %rdx		# restart at D row 0
	movq	%r9, %r8
	vbroadcastsd (%r8), %ymm1
	MM3_KSTORE
	leaq	-1(%rbx), %rcx		# nm-1 accum passes
	testq	%rcx, %rcx
	jz	.L2_next
.L2_acc:
	addq	$8, %r8
	addq	%rsi, %rdx
	vbroadcastsd (%r8), %ymm1
	MM3_KACCUM
	decq	%rcx
	jnz	.L2_acc
.L2_next:
	addq	%rdi, %r9
	addq	%rsi, %r11
	decq	%r10
	jnz	.L2_row

	# ---------------- Pass 3: G = E * F ----------------
	movq	%rbp, %r9		# E
	movq	96(%rsp), %r11		# G
	movq	%r13, %rdi
	shlq	$3, %rdi		# nj*8 (E row stride)
	movq	%r15, %rsi
	shlq	$3, %rsi		# nl*8 (G/F row bytes)
	movq	%r12, %r10		# ni rows
	movq	%rsi, %rax
	andq	$-32, %rax
	movq	%rax, -8(%rsp)
	movq	%rsi, %rax
	andq	$-16, %rax
	movq	%rax, -16(%rsp)
.L3_row:
	movq	72(%rsp), %rdx		# restart at F row 0
	movq	%r9, %r8
	vbroadcastsd (%r8), %ymm1
	MM3_KSTORE
	leaq	-1(%r13), %rcx		# nj-1 accum passes
	testq	%rcx, %rcx
	jz	.L3_next
.L3_acc:
	addq	$8, %r8
	addq	%rsi, %rdx
	vbroadcastsd (%r8), %ymm1
	MM3_KACCUM
	decq	%rcx
	jnz	.L3_acc
.L3_next:
	addq	%rdi, %r9
	addq	%rsi, %r11
	decq	%r10
	jnz	.L3_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
