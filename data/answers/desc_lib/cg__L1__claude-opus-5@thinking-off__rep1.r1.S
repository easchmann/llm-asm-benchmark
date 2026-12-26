	.text
	.globl cg
	.type cg, @function

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
#   rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work (at entry)

cg:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$120, %rsp

	mov	16(%rbp), %rax		# work

	# Stack frame layout (relative to %rbp):
	#  -56: nx
	#  -64: ny
	#  -72: nz
	#  -80: iters
	#  -88: b
	#  -96: x
	# -104: r pointer
	# -112: p pointer
	# -120: q pointer
	# -128: n  (nx*ny*nz)
	# -136: nyz (ny*nz)
	# -144: rr
	# -152: alpha / scratch
	mov	%rdi, -56(%rbp)
	mov	%rsi, -64(%rbp)
	mov	%rdx, -72(%rbp)
	mov	%rcx, -80(%rbp)
	mov	%r8,  -88(%rbp)
	mov	%r9,  -96(%rbp)

	mov	%rsi, %r10
	imul	%rdx, %r10		# ny*nz
	mov	%r10, -136(%rbp)
	mov	%r10, %r11
	imul	%rdi, %r11		# n = nx*ny*nz
	mov	%r11, -128(%rbp)

	# r = work, p = work + n, q = work + 2n
	mov	%rax, -104(%rbp)
	lea	(%rax,%r11,8), %rdx
	mov	%rdx, -112(%rbp)
	lea	(%rdx,%r11,8), %rdx
	mov	%rdx, -120(%rbp)

	#-----------------------------------------------------------
	# r = A(x)   then  r = b - r ;  p = r ;  rr = r.r
	#-----------------------------------------------------------
	mov	-96(%rbp), %rdi		# src = x
	mov	-104(%rbp), %rsi	# dst = r
	call	apply_A

	# r = b - r ; p = r ; rr = r.r
	mov	-128(%rbp), %rcx	# n
	mov	-88(%rbp), %rsi		# b
	mov	-104(%rbp), %rdi	# r
	mov	-112(%rbp), %r8		# p
	xorpd	%xmm2, %xmm2		# rr accumulator
	xor	%rax, %rax
.Linit_loop:
	cmp	%rcx, %rax
	jge	.Linit_done
	movsd	(%rsi,%rax,8), %xmm0
	subsd	(%rdi,%rax,8), %xmm0	# b - A(x)
	movsd	%xmm0, (%rdi,%rax,8)
	movsd	%xmm0, (%r8,%rax,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm2
	inc	%rax
	jmp	.Linit_loop
.Linit_done:
	movsd	%xmm2, -144(%rbp)	# rr

	#-----------------------------------------------------------
	# main loop
	#-----------------------------------------------------------
	mov	-80(%rbp), %r15		# iteration counter
.Lmain_loop:
	test	%r15, %r15
	jle	.Ldone
	dec	%r15

	# q = A(p)
	mov	-112(%rbp), %rdi
	mov	-120(%rbp), %rsi
	call	apply_A

	# pq = p.q
	mov	-128(%rbp), %rcx
	mov	-112(%rbp), %rdi
	mov	-120(%rbp), %rsi
	xorpd	%xmm2, %xmm2
	xor	%rax, %rax
.Lpq_loop:
	cmp	%rcx, %rax
	jge	.Lpq_done
	movsd	(%rdi,%rax,8), %xmm0
	mulsd	(%rsi,%rax,8), %xmm0
	addsd	%xmm0, %xmm2
	inc	%rax
	jmp	.Lpq_loop
.Lpq_done:
	# alpha = rr / pq
	movsd	-144(%rbp), %xmm0
	divsd	%xmm2, %xmm0
	movsd	%xmm0, -152(%rbp)	# alpha

	# x += alpha*p ; r -= alpha*q ; rr_new = r.r
	mov	-128(%rbp), %rcx
	mov	-96(%rbp), %rdi		# x
	mov	-112(%rbp), %rsi	# p
	mov	-104(%rbp), %r8		# r
	mov	-120(%rbp), %r9		# q
	movsd	-152(%rbp), %xmm3	# alpha
	xorpd	%xmm2, %xmm2		# rr_new
	xor	%rax, %rax
.Lupd_loop:
	cmp	%rcx, %rax
	jge	.Lupd_done
	movsd	(%rsi,%rax,8), %xmm0	# p
	mulsd	%xmm3, %xmm0		# alpha*p
	addsd	(%rdi,%rax,8), %xmm0
	movsd	%xmm0, (%rdi,%rax,8)	# x
	movsd	(%r9,%rax,8), %xmm1	# q
	mulsd	%xmm3, %xmm1		# alpha*q
	movsd	(%r8,%rax,8), %xmm0	# r
	subsd	%xmm1, %xmm0
	movsd	%xmm0, (%r8,%rax,8)
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm2
	inc	%rax
	jmp	.Lupd_loop
.Lupd_done:
	# beta = rr_new / rr
	movsd	%xmm2, %xmm4		# rr_new
	movsd	-144(%rbp), %xmm0
	movsd	%xmm4, %xmm1
	divsd	%xmm0, %xmm1		# beta
	movsd	%xmm4, -144(%rbp)	# rr = rr_new

	# p = r + beta*p
	mov	-128(%rbp), %rcx
	mov	-104(%rbp), %rdi	# r
	mov	-112(%rbp), %rsi	# p
	xor	%rax, %rax
.Lp_loop:
	cmp	%rcx, %rax
	jge	.Lp_done
	movsd	(%rsi,%rax,8), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	(%rdi,%rax,8), %xmm0
	movsd	%xmm0, (%rsi,%rax,8)
	inc	%rax
	jmp	.Lp_loop
.Lp_done:
	jmp	.Lmain_loop

.Ldone:
	movsd	-144(%rbp), %xmm0
	add	$120, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

#---------------------------------------------------------------------
# apply_A: dst = A(src)
#   rdi = src, rsi = dst
#   reads nx, ny, nz, nyz from the caller's frame via %rbp
#   clobbers rax, rcx, rdx, r8, r9, r10, r11, rbx, r12, r13, r14, xmm0-xmm2
#   (does not touch r15 or rbp)
#---------------------------------------------------------------------
apply_A:
	mov	-56(%rbp), %r8		# nx
	mov	-64(%rbp), %r9		# ny
	mov	-72(%rbp), %r10		# nz
	mov	-136(%rbp), %r11	# nyz

	movsd	.Lsix(%rip), %xmm2	# 6.0

	xor	%rbx, %rbx		# i = 0
.LAi:
	cmp	%r8, %rbx
	jge	.LAdone
	xor	%r12, %r12		# j = 0
.LAj:
	cmp	%r9, %r12
	jge	.LAi_next
	xor	%r13, %r13		# k = 0
.LAk:
	cmp	%r10, %r13
	jge	.LAj_next

	# idx = (i*ny + j)*nz + k
	mov	%rbx, %rax
	imul	%r9, %rax
	add	%r12, %rax
	imul	%r10, %rax
	add	%r13, %rax		# rax = idx

	movsd	(%rdi,%rax,8), %xmm0
	mulsd	%xmm2, %xmm0		# 6*u

	# i-1
	test	%rbx, %rbx
	jle	.LAni_m
	mov	%rax, %rcx
	sub	%r11, %rcx
	subsd	(%rdi,%rcx,8), %xmm0
.LAni_m:
	# i+1
	lea	1(%rbx), %rcx
	cmp	%r8, %rcx
	jge	.LAni_p
	mov	%rax, %rcx
	add	%r11, %rcx
	subsd	(%rdi,%rcx,8), %xmm0
.LAni_p:
	# j-1
	test	%r12, %r12
	jle	.LAnj_m
	mov	%rax, %rcx
	sub	%r10, %rcx
	subsd	(%rdi,%rcx,8), %xmm0
.LAnj_m:
	# j+1
	lea	1(%r12), %rcx
	cmp	%r9, %rcx
	jge	.LAnj_p
	mov	%rax, %rcx
	add	%r10, %rcx
	subsd	(%rdi,%rcx,8), %xmm0
.LAnj_p:
	# k-1
	test	%r13, %r13
	jle	.LAnk_m
	mov	%rax, %rcx
	dec	%rcx
	subsd	(%rdi,%rcx,8), %xmm0
.LAnk_m:
	# k+1
	lea	1(%r13), %rcx
	cmp	%r10, %rcx
	jge	.LAnk_p
	mov	%rax, %rcx
	inc	%rcx
	subsd	(%rdi,%rcx,8), %xmm0
.LAnk_p:
	movsd	%xmm0, (%rsi,%rax,8)

	inc	%r13
	jmp	.LAk
.LAj_next:
	inc	%r12
	jmp	.LAj
.LAi_next:
	inc	%rbx
	jmp	.LAi
.LAdone:
	ret

	.section .rodata
	.align 8
.Lsix:
	.double 6.0
