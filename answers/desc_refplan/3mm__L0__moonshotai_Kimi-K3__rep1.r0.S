	.text
	.globl	mm3
	.type	mm3, @function
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# after 6 pushes: 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F,
#                 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
#
# Per product X(p x q) = Y(p x r) * Z(r x q):
#   rbx=i, rbp=k, rax=j, r10=q&-4, r11=q,
#   r12=Z base, r13=X row ptr, r14=Y row ptr, r15=Z row ptr
#   ymm0=broadcast Y[i][k], ymm1=zero, ymm2=temp

mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ---------- Product 1: E = A * B  (p=ni, r=nk, q=nj) ----------
	movq	64(%rsp), %r12		# r12 = B
	movq	%rsi, %r11		# r11 = q = nj
	movq	%rsi, %r10
	andq	$-4, %r10		# r10 = nj & -4
	xorl	%ebx, %ebx		# i = 0
	movq	%r9, %r13		# X row ptr = E
	movq	56(%rsp), %r14		# Y row ptr = A
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done
	vxorpd	%ymm1, %ymm1, %ymm1	# zero row i of E
	xorl	%eax, %eax
.Lp1_zv:
	cmpq	%r10, %rax
	jge	.Lp1_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%r11, %rax
	jge	.Lp1_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_zs
.Lp1_zd:
	xorl	%ebp, %ebp		# k = 0
	movq	%r12, %r15		# Z row ptr = B
.Lp1_k:
	cmpq	%rdx, %rbp		# k < nk ?
	jge	.Lp1_kd
	vbroadcastsd (%r14,%rbp,8), %ymm0	# A[i][k]
	xorl	%eax, %eax
.Lp1_jv:
	cmpq	%r10, %rax
	jge	.Lp1_js
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%r13,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmpq	%r11, %rax
	jge	.Lp1_kn
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp1_js
.Lp1_kn:
	incq	%rbp
	leaq	(%r15,%r11,8), %r15	# next row of B
	jmp	.Lp1_k
.Lp1_kd:
	leaq	(%r13,%r11,8), %r13	# next row of E
	leaq	(%r14,%rdx,8), %r14	# next row of A
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

	# ---------- Product 2: F = C * D  (p=nj, r=nm, q=nl) ----------
	movq	88(%rsp), %r12		# r12 = D
	movq	%rcx, %r11		# r11 = q = nl
	movq	%rcx, %r10
	andq	$-4, %r10		# r10 = nl & -4
	xorl	%ebx, %ebx		# i = 0
	movq	72(%rsp), %r13		# X row ptr = F
	movq	80(%rsp), %r14		# Y row ptr = C
.Lp2_i:
	cmpq	%rsi, %rbx
	jge	.Lp2_done
	vxorpd	%ymm1, %ymm1, %ymm1	# zero row i of F
	xorl	%eax, %eax
.Lp2_zv:
	cmpq	%r10, %rax
	jge	.Lp2_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_zv
.Lp2_zs:
	cmpq	%r11, %rax
	jge	.Lp2_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp2_zs
.Lp2_zd:
	xorl	%ebp, %ebp		# k = 0
	movq	%r12, %r15		# Z row ptr = D
.Lp2_k:
	cmpq	%r8, %rbp		# k < nm ?
	jge	.Lp2_kd
	vbroadcastsd (%r14,%rbp,8), %ymm0	# C[i][k]
	xorl	%eax, %eax
.Lp2_jv:
	cmpq	%r10, %rax
	jge	.Lp2_js
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%r13,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_jv
.Lp2_js:
	cmpq	%r11, %rax
	jge	.Lp2_kn
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp2_js
.Lp2_kn:
	incq	%rbp
	leaq	(%r15,%r11,8), %r15	# next row of D
	jmp	.Lp2_k
.Lp2_kd:
	leaq	(%r13,%r11,8), %r13	# next row of F
	leaq	(%r14,%r8,8), %r14	# next row of C
	incq	%rbx
	jmp	.Lp2_i
.Lp2_done:

	# ---------- Product 3: G = E * F  (p=ni, r=nj, q=nl) ----------
	movq	72(%rsp), %r12		# r12 = F
	movq	%rcx, %r11		# r11 = q = nl
	movq	%rcx, %r10
	andq	$-4, %r10		# r10 = nl & -4
	xorl	%ebx, %ebx		# i = 0
	movq	96(%rsp), %r13		# X row ptr = G
	movq	%r9, %r14		# Y row ptr = E
.Lp3_i:
	cmpq	%rdi, %rbx
	jge	.Lp3_done
	vxorpd	%ymm1, %ymm1, %ymm1	# zero row i of G
	xorl	%eax, %eax
.Lp3_zv:
	cmpq	%r10, %rax
	jge	.Lp3_zs
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp3_zv
.Lp3_zs:
	cmpq	%r11, %rax
	jge	.Lp3_zd
	movq	$0, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp3_zs
.Lp3_zd:
	xorl	%ebp, %ebp		# k = 0
	movq	%r12, %r15		# Z row ptr = F
.Lp3_k:
	cmpq	%rsi, %rbp		# k < nj ?
	jge	.Lp3_kd
	vbroadcastsd (%r14,%rbp,8), %ymm0	# E[i][k]
	xorl	%eax, %eax
.Lp3_jv:
	cmpq	%r10, %rax
	jge	.Lp3_js
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%r13,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lp3_jv
.Lp3_js:
	cmpq	%r11, %rax
	jge	.Lp3_kn
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r13,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Lp3_js
.Lp3_kn:
	incq	%rbp
	leaq	(%r15,%r11,8), %r15	# next row of F
	jmp	.Lp3_k
.Lp3_kd:
	leaq	(%r13,%r11,8), %r13	# next row of G
	leaq	(%r14,%rsi,8), %r14	# next row of E
	incq	%rbx
	jmp	.Lp3_i
.Lp3_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
