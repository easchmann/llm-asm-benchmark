	.text
	.globl	mm3
	.type	mm3, @function

## void mm3(long ni, long nj, long nk, long nl, long nm,
##          double *E, const double *A, const double *B,
##          double *F, const double *C, const double *D, double *G)
##
## Computes G = (A B)(C D) as three sequential matrix multiplications:
##   Phase 1: E = A * B   (ni x nj) = (ni x nk)(nk x nj)
##   Phase 2: F = C * D   (nj x nl) = (nj x nm)(nm x nl)
##   Phase 3: G = E * F   (ni x nl) = (ni x nj)(nj x nl)
##
## Entry (System V AMD64):
##   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
##   [rsp+8] = A, [rsp+16] = B, [rsp+24] = F,
##   [rsp+32] = C, [rsp+40] = D, [rsp+48] = G
## After six pushes below, stack args live at:
##   [rsp+56] = A, [rsp+64] = B, [rsp+72] = F,
##   [rsp+80] = C, [rsp+88] = D, [rsp+96] = G
## rsp is never modified again, so these slots stay valid throughout.

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vxorpd	%ymm0, %ymm0, %ymm0	# constant zero for clearing rows

## ------------------------------------------------------------------
## Phase 1: E = A * B
##   rbx = nj-4 (vector limit)         r12 = B base
##   r13 = &A[i][0] (+= nk*8 per i)    r14 = &E[i][0] (+= nj*8 per i)
##   r15 = &B[p][0] (reset to B, += nj*8 per p)
##   rax = i (< rdi), r10 = p (< rdx), r11 = j (< rsi)
## ------------------------------------------------------------------
	movq	56(%rsp), %r13		# r13 = A
	movq	64(%rsp), %r12		# r12 = B base
	movq	%r9, %r14		# r14 = E
	leaq	-4(%rsi), %rbx		# rbx = nj - 4
	xorl	%eax, %eax		# i = 0

.Lp1_outer:
	## zero E[i][0..nj)
	xorl	%r11d, %r11d
.Lp1_zero_vec:
	cmpq	%rbx, %r11
	jg	.Lp1_zero_scalar
	vmovupd	%ymm0, (%r14,%r11,8)
	addq	$4, %r11
	jmp	.Lp1_zero_vec
.Lp1_zero_scalar:
	cmpq	%rsi, %r11
	jge	.Lp1_mid_init
	vmovsd	%xmm0, (%r14,%r11,8)
	incq	%r11
	jmp	.Lp1_zero_scalar

.Lp1_mid_init:
	xorl	%r10d, %r10d		# p = 0
	movq	%r12, %r15		# r15 = &B[0][0]
.Lp1_mid:
	vbroadcastsd (%r13,%r10,8), %ymm1	# ymm1 = A[i][p]
	xorl	%r11d, %r11d
.Lp1_inner_vec:
	cmpq	%rbx, %r11
	jg	.Lp1_inner_scalar
	vmovupd	(%r15,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vmovupd	(%r14,%r11,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r14,%r11,8)
	addq	$4, %r11
	jmp	.Lp1_inner_vec
.Lp1_inner_scalar:
	cmpq	%rsi, %r11
	jge	.Lp1_mid_next
	vmovsd	(%r15,%r11,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vmovsd	(%r14,%r11,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%r14,%r11,8)
	incq	%r11
	jmp	.Lp1_inner_scalar
.Lp1_mid_next:
	leaq	(%r15,%rsi,8), %r15	# next B row
	incq	%r10
	cmpq	%rdx, %r10
	jl	.Lp1_mid

	leaq	(%r13,%rdx,8), %r13	# next A row
	leaq	(%r14,%rsi,8), %r14	# next E row
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lp1_outer

## ------------------------------------------------------------------
## Phase 2: F = C * D
##   rbp = nl-4 (vector limit)         r15 = D base
##   r14 = &C[j][0] (+= nm*8 per j)    r13 = &F[j][0] (+= nl*8 per j)
##   rbx = &D[m][0] (reset to D, += nl*8 per m)
##   rax = j (< rsi), r10 = m (< r8), r11 = l (< rcx)
## ------------------------------------------------------------------
	movq	80(%rsp), %r14		# r14 = C
	movq	72(%rsp), %r13		# r13 = F
	movq	88(%rsp), %r15		# r15 = D base
	leaq	-4(%rcx), %rbp		# rbp = nl - 4
	xorl	%eax, %eax		# j = 0

.Lp2_outer:
	## zero F[j][0..nl)
	xorl	%r11d, %r11d
.Lp2_zero_vec:
	cmpq	%rbp, %r11
	jg	.Lp2_zero_scalar
	vmovupd	%ymm0, (%r13,%r11,8)
	addq	$4, %r11
	jmp	.Lp2_zero_vec
.Lp2_zero_scalar:
	cmpq	%rcx, %r11
	jge	.Lp2_mid_init
	vmovsd	%xmm0, (%r13,%r11,8)
	incq	%r11
	jmp	.Lp2_zero_scalar

.Lp2_mid_init:
	xorl	%r10d, %r10d		# m = 0
	movq	%r15, %rbx		# rbx = &D[0][0]
.Lp2_mid:
	vbroadcastsd (%r14,%r10,8), %ymm1	# ymm1 = C[j][m]
	xorl	%r11d, %r11d
.Lp2_inner_vec:
	cmpq	%rbp, %r11
	jg	.Lp2_inner_scalar
	vmovupd	(%rbx,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vmovupd	(%r13,%r11,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%r11,8)
	addq	$4, %r11
	jmp	.Lp2_inner_vec
.Lp2_inner_scalar:
	cmpq	%rcx, %r11
	jge	.Lp2_mid_next
	vmovsd	(%rbx,%r11,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vmovsd	(%r13,%r11,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%r13,%r11,8)
	incq	%r11
	jmp	.Lp2_inner_scalar
.Lp2_mid_next:
	leaq	(%rbx,%rcx,8), %rbx	# next D row
	incq	%r10
	cmpq	%r8, %r10
	jl	.Lp2_mid

	leaq	(%r14,%r8,8), %r14	# next C row
	leaq	(%r13,%rcx,8), %r13	# next F row
	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lp2_outer

## ------------------------------------------------------------------
## Phase 3: G = E * F
##   rdx = nl-4 (vector limit; nk is dead)
##   r13 = F base
##   rbx = &E[i][0] (+= nj*8 per i)    r12 = &G[i][0] (+= nl*8 per i)
##   r14 = &F[j][0] (reset to F, += nl*8 per j)
##   rax = i (< rdi), r10 = j (< rsi), r11 = l (< rcx)
## ------------------------------------------------------------------
	movq	72(%rsp), %r13		# r13 = F base
	movq	%r9, %rbx		# rbx = E
	movq	96(%rsp), %r12		# r12 = G
	leaq	-4(%rcx), %rdx		# rdx = nl - 4
	xorl	%eax, %eax		# i = 0

.Lp3_outer:
	## zero G[i][0..nl)
	xorl	%r11d, %r11d
.Lp3_zero_vec:
	cmpq	%rdx, %r11
	jg	.Lp3_zero_scalar
	vmovupd	%ymm0, (%r12,%r11,8)
	addq	$4, %r11
	jmp	.Lp3_zero_vec
.Lp3_zero_scalar:
	cmpq	%rcx, %r11
	jge	.Lp3_mid_init
	vmovsd	%xmm0, (%r12,%r11,8)
	incq	%r11
	jmp	.Lp3_zero_scalar

.Lp3_mid_init:
	xorl	%r10d, %r10d		# j = 0
	movq	%r13, %r14		# r14 = &F[0][0]
.Lp3_mid:
	vbroadcastsd (%rbx,%r10,8), %ymm1	# ymm1 = E[i][j]
	xorl	%r11d, %r11d
.Lp3_inner_vec:
	cmpq	%rdx, %r11
	jg	.Lp3_inner_scalar
	vmovupd	(%r14,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2
	vmovupd	(%r12,%r11,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r12,%r11,8)
	addq	$4, %r11
	jmp	.Lp3_inner_vec
.Lp3_inner_scalar:
	cmpq	%rcx, %r11
	jge	.Lp3_mid_next
	vmovsd	(%r14,%r11,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2
	vmovsd	(%r12,%r11,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm2
	vmovsd	%xmm2, (%r12,%r11,8)
	incq	%r11
	jmp	.Lp3_inner_scalar
.Lp3_mid_next:
	leaq	(%r14,%rcx,8), %r14	# next F row
	incq	%r10
	cmpq	%rsi, %r10
	jl	.Lp3_mid

	leaq	(%rbx,%rsi,8), %rbx	# next E row
	leaq	(%r12,%rcx,8), %r12	# next G row
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lp3_outer

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
