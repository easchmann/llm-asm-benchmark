# mm2: D = beta*D + alpha*(A*B)*C   (tmp used as scratch, row-major arrays)
#
# double mm2(long ni,nj,nk,nl, double alpha, double beta,
#            double *tmp, const double *A, const double *B,
#            const double *C, double *D)
#
# Register map
#   r15 = ni (outer counter)   r12 = nj   r13 = nk   r14 = nl
#   r10 = B base (fixed)       r11 = C base (fixed)   rbx = D base (fixed)
#   rdi = A row pointer (walking)  rsi = tmp row pointer (walking)
#   rdx = D row pointer (walking)
#   r8, r9, rbp, rax, rcx = scratch / inner walkers & counters
#   ymm6 = alpha broadcast, ymm7 = beta broadcast

	.file	"mm2.S"
	.text

	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# after 6 pushes the incoming stack args are at 56/64/72(%rsp)
	movq	56(%rsp), %r10		# B
	movq	64(%rsp), %r11		# C
	movq	72(%rsp), %rbx		# D

	movq	%rsi, %r12		# nj
	movq	%rdx, %r13		# nk
	movq	%rcx, %r14		# nl
	movq	%rdi, %r15		# ni

	movq	%r8, %rsi		# tmp row pointer
	movq	%r9, %rdi		# A row pointer
	movq	%rbx, %rdx		# D row pointer

	vbroadcastsd	%xmm0, %ymm6	# ymm6 = alpha
	vbroadcastsd	%xmm1, %ymm7	# ymm7 = beta

	testq	%r15, %r15
	jle	.Ldone

# ======================================================================
.Lrow:
	# ---------- Phase 1a: clear the tmp row -------------------------
	movq	%rsi, %r8
	movq	%r12, %r9
	vpxor	%ymm2, %ymm2, %ymm2
.Lzero:
	cmpq	$8, %r9
	jb	.Lzero1
	vmovupd	%ymm2, (%r8)
	vmovupd	%ymm2, 32(%r8)
	addq	$64, %r8
	subq	$8, %r9
	jmp	.Lzero
.Lzero1:
	cmpq	$4, %r9
	jb	.Lzero2
	vmovupd	%ymm2, (%r8)
	addq	$32, %r8
	subq	$4, %r9
.Lzero2:
	testq	%r9, %r9
	jz	.Lzero_done
.Lzero_s:
	vmovsd	%xmm2, (%r8)		# xmm2 == 0.0
	addq	$8, %r8
	decq	%r9
	jnz	.Lzero_s
.Lzero_done:

	# ---------- Phase 1b: tmp[i,:] += alpha*A[i,k] * B[k,:] ---------
	movq	%rdi, %rax		# &A[i,0]
	movq	%r10, %rbp		# &B[0,0]
	movq	%r13, %rcx		# k counter
.Lk:
	vmovsd	(%rax), %xmm3
	vmulsd	%xmm6, %xmm3, %xmm3	# alpha * A[i,k]
	vbroadcastsd	%xmm3, %ymm2
	addq	$8, %rax

	movq	%rsi, %r8		# tmp row walk
	movq	%r12, %r9		# j counter
.Lk_vec:
	cmpq	$8, %r9
	jb	.Lk_vec4
	vmovupd	(%rbp), %ymm3
	vmovupd	32(%rbp), %ymm4
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r8), %ymm3, %ymm3
	vaddpd	32(%r8), %ymm4, %ymm4
	vmovupd	%ymm3, (%r8)
	vmovupd	%ymm4, 32(%r8)
	addq	$64, %rbp
	addq	$64, %r8
	subq	$8, %r9
	jmp	.Lk_vec
.Lk_vec4:
	cmpq	$4, %r9
	jb	.Lk_scal
	vmovupd	(%rbp), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%r8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8)
	addq	$32, %rbp
	addq	$32, %r8
	subq	$4, %r9
.Lk_scal:
	testq	%r9, %r9
	jz	.Lk_done
.Lk_s:
	vmovsd	(%rbp), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8)
	addq	$8, %rbp
	addq	$8, %r8
	decq	%r9
	jnz	.Lk_s
.Lk_done:
	decq	%rcx
	jnz	.Lk

	# ---------- Phase 2a: D[i,:] *= beta ---------------------------
	movq	%rdx, %r8
	movq	%r14, %rcx
.Lscale:
	cmpq	$8, %rcx
	jb	.Lscale4
	vmovupd	(%r8), %ymm3
	vmovupd	32(%r8), %ymm4
	vmulpd	%ymm7, %ymm3, %ymm3
	vmulpd	%ymm7, %ymm4, %ymm4
	vmovupd	%ymm3, (%r8)
	vmovupd	%ymm4, 32(%r8)
	addq	$64, %r8
	subq	$8, %rcx
	jmp	.Lscale
.Lscale4:
	cmpq	$4, %rcx
	jb	.Lscale_s
	vmovupd	(%r8), %ymm3
	vmulpd	%ymm7, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8)
	addq	$32, %r8
	subq	$4, %rcx
.Lscale_s:
	testq	%rcx, %rcx
	jz	.Lscale_done
.Lscale_ss:
	vmovsd	(%r8), %xmm3
	vmulsd	%xmm7, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8)
	addq	$8, %r8
	decq	%rcx
	jnz	.Lscale_ss
.Lscale_done:

	# ---------- Phase 2b: D[i,:] += tmp[i,j] * C[j,:] --------------
	movq	%rsi, %r9		# &tmp[i,0]
	movq	%r11, %rbp		# &C[0,0]
	movq	%r12, %rax		# j counter
.Lj2:
	vmovsd	(%r9), %xmm3
	addq	$8, %r9
	vbroadcastsd	%xmm3, %ymm2

	movq	%rdx, %r8		# D row walk
	movq	%r14, %rcx		# l counter
.Ll_vec:
	cmpq	$8, %rcx
	jb	.Ll_vec4
	vmovupd	(%rbp), %ymm3
	vmovupd	32(%rbp), %ymm4
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r8), %ymm3, %ymm3
	vaddpd	32(%r8), %ymm4, %ymm4
	vmovupd	%ymm3, (%r8)
	vmovupd	%ymm4, 32(%r8)
	addq	$64, %rbp
	addq	$64, %r8
	subq	$8, %rcx
	jmp	.Ll_vec
.Ll_vec4:
	cmpq	$4, %rcx
	jb	.Ll_scal
	vmovupd	(%rbp), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%r8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8)
	addq	$32, %rbp
	addq	$32, %r8
	subq	$4, %rcx
.Ll_scal:
	testq	%rcx, %rcx
	jz	.Ll_done
.Ll_s:
	vmovsd	(%rbp), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8)
	addq	$8, %rbp
	addq	$8, %r8
	decq	%rcx
	jnz	.Ll_s
.Ll_done:
	decq	%rax
	jnz	.Lj2

	# ---------- next row -------------------------------------------
	leaq	(%rdi,%r13,8), %rdi	# A  += nk
	leaq	(%rsi,%r12,8), %rsi	# tmp += nj
	leaq	(%rdx,%r14,8), %rdx	# D  += nl
	decq	%r15
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
