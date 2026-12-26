# mm3.S — x86-64, System V AMD64, GNU as, AT&T syntax
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A*B)*(C*D), using E and F as scratch:
#   Phase 0a: E = A * B   (ni x nj, contraction over nk)
#   Phase 0b: F = C * D   (nj x nl, contraction over nm)
#   Phase 1 : G = E * F   (ni x nl, contraction over nj)
#
# Args on entry:
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
# After 6 callee-saved pushes (+48 bytes):
#   [rsp+56]=A [rsp+64]=B [rsp+72]=F [rsp+80]=C [rsp+88]=D [rsp+96]=G
#
# Callee-saved assignments:
#   rbx=ni  rbp=nj  r12=nk  r13=nl  r14=nm  r15=E
#
# Uses AVX only (vmulpd/vaddpd, no FMA), 4 doubles per ymm vector,
# scalar SSE tail for the n%4 remainder of each row.

	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rbx = ni
	movq	%rsi, %rbp		# rbp = nj
	movq	%rdx, %r12		# r12 = nk
	movq	%rcx, %r13		# r13 = nl
	movq	%r8,  %r14		# r14 = nm
	movq	%r9,  %r15		# r15 = E

# ==================================================================
# Phase 0a: E = A * B
# ==================================================================

	# ---- zero E (ni*nj doubles) ----
	movq	%rbx, %rax
	imulq	%rbp, %rax		# rax = total = ni*nj
	movq	%rax, %rcx
	andq	$-4, %rcx		# total & ~3
	leaq	(%r15,%rcx,8), %rdx	# vector end
	leaq	(%r15,%rax,8), %rdi	# scalar end
	movq	%r15, %rsi		# cursor
	vxorpd	%ymm0, %ymm0, %ymm0
.LzE_v:
	cmpq	%rdx, %rsi
	jae	.LzE_s
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	jmp	.LzE_v
.LzE_s:
	cmpq	%rdi, %rsi
	jae	.LzE_done
	movq	$0, (%rsi)
	addq	$8, %rsi
	jmp	.LzE_s
.LzE_done:

	# ---- multiply ----
	leaq	0(,%r12,8), %r9		# r9  = nk*8  (A row stride)
	leaq	0(,%rbp,8), %r11	# r11 = nj*8  (E,B row stride / inner bytes)
	movq	%rbp, %r10
	andq	$-4, %r10
	leaq	0(,%r10,8), %r10	# r10 = (nj & ~3)*8 (vector byte bound)

	xorl	%ecx, %ecx		# i = 0
	movq	%r15, %rsi		# rsi = E row
	movq	56(%rsp), %rdi		# rdi = A row
.Lp0a_i:
	cmpq	%rbx, %rcx
	jae	.Lp0a_done
	movq	64(%rsp), %rdx		# rdx = B row (reset each i)
	xorl	%r8d, %r8d		# k = 0
.Lp0a_k:
	cmpq	%r12, %r8
	jae	.Lp0a_kdone
	vbroadcastsd (%rdi,%r8,8), %ymm0
	xorl	%eax, %eax		# rax = j byte offset
.Lp0a_v:
	cmpq	%r10, %rax
	jae	.Lp0a_t
	vmovupd	(%rsi,%rax), %ymm1
	vmovupd	(%rdx,%rax), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax)
	addq	$32, %rax
	jmp	.Lp0a_v
.Lp0a_t:
	cmpq	%r11, %rax
	jae	.Lp0a_jdone
	vmovsd	(%rsi,%rax), %xmm1
	vmovsd	(%rdx,%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rax)
	addq	$8, %rax
	jmp	.Lp0a_t
.Lp0a_jdone:
	addq	%r11, %rdx		# B row += nj*8
	incq	%r8
	jmp	.Lp0a_k
.Lp0a_kdone:
	addq	%r11, %rsi		# E row += nj*8
	addq	%r9,  %rdi		# A row += nk*8
	incq	%rcx
	jmp	.Lp0a_i
.Lp0a_done:

# ==================================================================
# Phase 0b: F = C * D
# ==================================================================

	# ---- zero F (nj*nl doubles) ----
	movq	%rbp, %rax
	imulq	%r13, %rax		# rax = total = nj*nl
	movq	72(%rsp), %rsi		# F
	movq	%rax, %rcx
	andq	$-4, %rcx
	leaq	(%rsi,%rcx,8), %rdx	# vector end
	leaq	(%rsi,%rax,8), %rdi	# scalar end
	vxorpd	%ymm0, %ymm0, %ymm0
.LzF_v:
	cmpq	%rdx, %rsi
	jae	.LzF_s
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	jmp	.LzF_v
.LzF_s:
	cmpq	%rdi, %rsi
	jae	.LzF_done
	movq	$0, (%rsi)
	addq	$8, %rsi
	jmp	.LzF_s
.LzF_done:

	# ---- multiply ----
	leaq	0(,%r14,8), %r9		# r9  = nm*8  (C row stride)
	leaq	0(,%r13,8), %r11	# r11 = nl*8  (F,D row stride / inner bytes)
	movq	%r13, %r10
	andq	$-4, %r10
	leaq	0(,%r10,8), %r10	# r10 = (nl & ~3)*8

	xorl	%ecx, %ecx		# i = 0
	movq	72(%rsp), %rsi		# rsi = F row
	movq	80(%rsp), %rdi		# rdi = C row
.Lp0b_i:
	cmpq	%rbp, %rcx
	jae	.Lp0b_done
	movq	88(%rsp), %rdx		# rdx = D row
	xorl	%r8d, %r8d		# k = 0
.Lp0b_k:
	cmpq	%r14, %r8
	jae	.Lp0b_kdone
	vbroadcastsd (%rdi,%r8,8), %ymm0
	xorl	%eax, %eax
.Lp0b_v:
	cmpq	%r10, %rax
	jae	.Lp0b_t
	vmovupd	(%rsi,%rax), %ymm1
	vmovupd	(%rdx,%rax), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax)
	addq	$32, %rax
	jmp	.Lp0b_v
.Lp0b_t:
	cmpq	%r11, %rax
	jae	.Lp0b_jdone
	vmovsd	(%rsi,%rax), %xmm1
	vmovsd	(%rdx,%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rax)
	addq	$8, %rax
	jmp	.Lp0b_t
.Lp0b_jdone:
	addq	%r11, %rdx		# D row += nl*8
	incq	%r8
	jmp	.Lp0b_k
.Lp0b_kdone:
	addq	%r11, %rsi		# F row += nl*8
	addq	%r9,  %rdi		# C row += nm*8
	incq	%rcx
	jmp	.Lp0b_i
.Lp0b_done:

# ==================================================================
# Phase 1: G = E * F
# ==================================================================

	# ---- zero G (ni*nl doubles) ----
	movq	%rbx, %rax
	imulq	%r13, %rax		# rax = total = ni*nl
	movq	96(%rsp), %rsi		# G
	movq	%rax, %rcx
	andq	$-4, %rcx
	leaq	(%rsi,%rcx,8), %rdx	# vector end
	leaq	(%rsi,%rax,8), %rdi	# scalar end
	vxorpd	%ymm0, %ymm0, %ymm0
.LzG_v:
	cmpq	%rdx, %rsi
	jae	.LzG_s
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	jmp	.LzG_v
.LzG_s:
	cmpq	%rdi, %rsi
	jae	.LzG_done
	movq	$0, (%rsi)
	addq	$8, %rsi
	jmp	.LzG_s
.LzG_done:

	# ---- multiply ----
	leaq	0(,%rbp,8), %r9		# r9  = nj*8  (E row stride)
	leaq	0(,%r13,8), %r11	# r11 = nl*8  (G,F row stride / inner bytes)
	movq	%r13, %r10
	andq	$-4, %r10
	leaq	0(,%r10,8), %r10	# r10 = (nl & ~3)*8

	xorl	%ecx, %ecx		# i = 0
	movq	96(%rsp), %rsi		# rsi = G row
	movq	%r15, %rdi		# rdi = E row
.Lp1_i:
	cmpq	%rbx, %rcx
	jae	.Lp1_done
	movq	72(%rsp), %rdx		# rdx = F row
	xorl	%r8d, %r8d		# k = 0
.Lp1_k:
	cmpq	%rbp, %r8
	jae	.Lp1_kdone
	vbroadcastsd (%rdi,%r8,8), %ymm0
	xorl	%eax, %eax
.Lp1_v:
	cmpq	%r10, %rax
	jae	.Lp1_t
	vmovupd	(%rsi,%rax), %ymm1
	vmovupd	(%rdx,%rax), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rax)
	addq	$32, %rax
	jmp	.Lp1_v
.Lp1_t:
	cmpq	%r11, %rax
	jae	.Lp1_jdone
	vmovsd	(%rsi,%rax), %xmm1
	vmovsd	(%rdx,%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rax)
	addq	$8, %rax
	jmp	.Lp1_t
.Lp1_jdone:
	addq	%r11, %rdx		# F row += nl*8
	incq	%r8
	jmp	.Lp1_k
.Lp1_kdone:
	addq	%r11, %rsi		# G row += nl*8
	addq	%r9,  %rdi		# E row += nj*8
	incq	%rcx
	jmp	.Lp1_i
.Lp1_done:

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
