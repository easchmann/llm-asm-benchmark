/* cg(x86-64, SysV, AT&T) — Conjugate Gradient with stencil apply, SSE2/AVX only. */

	.text
	.globl	cg
	.type	cg, @function

/* Register usage (callee-saved, live across internal routines):
   rbx = work, rbp = iters, r12 = n, r13 = 8*ny*nz (byte stride i),
   r14 = 8*nz (byte stride j), r15 = x
   Shared frame (after 6 pushes + sub $64):
     0(%rsp)=nx  8(%rsp)=ny 16(%rsp)=alpha/beta 24(%rsp)=rr
     32(%rsp)=iters 40(%rsp)=b 48(%rsp)=nz 120(%rsp)=work (stack arg)

   Internal routines (reached by jmp, return via jmp *%rax):
     a_apply: u in %rdi, v in %rsi, return addr in %rax
     a_dot:   a in %rdi, b in %rsi, n in %r12, return addr in %rax, sum -> %xmm0
*/

cg:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	movq	%r9, %r15			/* x */
	movq	%r8, 40(%rsp)			/* b */
	movq	%rcx, 32(%rsp)			/* iters */

	movq	%rsi, %r13
	imulq	%rdx, %r13			/* ny*nz */
	shlq	$3, %r13			/* byte stride for i */
	movq	%rdx, %r14
	shlq	$3, %r14			/* byte stride for j */
	movq	%r13, %r12
	shrq	$3, %r12
	imulq	%rdi, %r12			/* n = nx*ny*nz */

	movq	%rdi, 0(%rsp)			/* nx */
	movq	%rsi, 8(%rsp)			/* ny */
	movq	%rdx, 48(%rsp)			/* nz */

	movq	120(%rsp), %rbx			/* work */

	/* q = apply(x) */
	movq	%r15, %rdi			/* u = x */
	movq	%r12, %r10
	shlq	$4, %r10
	leaq	(%rbx, %r10), %rsi		/* v = work + 2n */
	leaq	.Lret1(%rip), %rax
	jmp	a_apply
.Lret1:

	/* r = b - q ; p = r */
	movq	40(%rsp), %rsi			/* b */
	movq	%rbx, %rdi			/* r out */
	movq	%r12, %r10
	shlq	$4, %r10
	leaq	(%rbx, %r10), %rdx		/* q */
	leaq	(%rbx, %r12, 8), %rcx		/* p out */
	movq	%r12, %r10
	shrq	$2, %r10
	testq	%r10, %r10
	jz	.L1tail
.L1blk:
	vmovupd	(%rsi), %ymm0			/* b */
	vmovupd	(%rdx), %ymm1			/* q */
	vsubpd	%ymm1, %ymm0, %ymm2
	vmovupd	%ymm2, (%rdi)			/* r */
	vmovupd	%ymm2, (%rcx)			/* p */
	addq	$32, %rdi
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %rcx
	decq	%r10
	jnz	.L1blk
.L1tail:
	movq	%r12, %r11
	andq	$3, %r11
	testq	%r11, %r11
	jz	.L1done
.L1tp:
	vmovsd	(%rsi), %xmm0
	vmovsd	(%rdx), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm2
	vmovsd	%xmm2, (%rdi)
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%r11
	jnz	.L1tp
.L1done:

	/* rr = dot(r, r) */
	movq	%rbx, %rdi
	movq	%rbx, %rsi
	leaq	.Lret2(%rip), %rax
	jmp	a_dot
.Lret2:
	vmovsd	%xmm0, 24(%rsp)			/* rr */

	movq	32(%rsp), %rbp
	testq	%rbp, %rbp
	je	.Lend
.Liter:
	/* q = apply(p) */
	leaq	(%rbx, %r12, 8), %rdi		/* p */
	movq	%r12, %r10
	shlq	$4, %r10
	leaq	(%rbx, %r10), %rsi		/* q */
	leaq	.Lret3(%rip), %rax
	jmp	a_apply
.Lret3:

	/* alpha = rr / dot(p, q) */
	leaq	(%rbx, %r12, 8), %rdi		/* p */
	movq	%r12, %r10
	shlq	$4, %r10
	leaq	(%rbx, %r10), %rsi		/* q */
	leaq	.Lret4(%rip), %rax
	jmp	a_dot
.Lret4:
	vmovsd	24(%rsp), %xmm1			/* rr */
	vdivsd	%xmm0, %xmm1, %xmm1		/* alpha = rr / pq */
	vmovsd	%xmm1, 16(%rsp)

	/* x += alpha*p ; r -= alpha*q */
	vbroadcastsd 16(%rsp), %ymm4
	movq	%r15, %rcx			/* x */
	leaq	(%rbx, %r12, 8), %rdx		/* p */
	movq	%r12, %r10
	shlq	$4, %r10
	leaq	(%rbx, %r10), %rsi		/* q */
	movq	%rbx, %r8			/* r */
	movq	%r12, %r10
	shrq	$2, %r10
	testq	%r10, %r10
	jz	.L2tail
.L2blk:
	vmovupd	(%rcx), %ymm0			/* x */
	vmovupd	(%rdx), %ymm1			/* p */
	vmovupd	(%r8), %ymm2			/* r */
	vmovupd	(%rsi), %ymm3			/* q */
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmulpd	%ymm4, %ymm3, %ymm3
	vsubpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm0, (%rcx)
	vmovupd	%ymm2, (%r8)
	addq	$32, %rcx
	addq	$32, %rdx
	addq	$32, %r8
	addq	$32, %rsi
	decq	%r10
	jnz	.L2blk
.L2tail:
	movq	%r12, %r11
	andq	$3, %r11
	testq	%r11, %r11
	jz	.L2done
.L2tp:
	vmovsd	(%rcx), %xmm0			/* x */
	vmovsd	(%rdx), %xmm1			/* p */
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)
	vmovsd	(%r8), %xmm2			/* r */
	vmovsd	(%rsi), %xmm3			/* q */
	vmulsd	%xmm4, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r8)
	addq	$8, %rcx
	addq	$8, %rdx
	addq	$8, %r8
	addq	$8, %rsi
	decq	%r11
	jnz	.L2tp
.L2done:

	/* rr_new = dot(r, r) ; beta = rr_new / rr ; rr = rr_new */
	movq	%rbx, %rdi
	movq	%rbx, %rsi
	leaq	.Lret5(%rip), %rax
	jmp	a_dot
.Lret5:
	vmovsd	24(%rsp), %xmm2			/* old rr */
	vdivsd	%xmm2, %xmm0, %xmm2		/* beta = rr_new / rr */
	vmovsd	%xmm2, 16(%rsp)
	vmovsd	%xmm0, 24(%rsp)			/* rr = rr_new */

	/* p = r + beta*p */
	vbroadcastsd 16(%rsp), %ymm4
	leaq	(%rbx, %r12, 8), %rdx		/* p */
	movq	%rbx, %r8			/* r */
	movq	%r12, %r10
	shrq	$2, %r10
	testq	%r10, %r10
	jz	.L3tail
.L3blk:
	vmovupd	(%rdx), %ymm0			/* p */
	vmovupd	(%r8), %ymm1			/* r */
	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %r8
	decq	%r10
	jnz	.L3blk
.L3tail:
	movq	%r12, %r11
	andq	$3, %r11
	testq	%r11, %r11
	jz	.L3done
.L3tp:
	vmovsd	(%rdx), %xmm0			/* p */
	vmovsd	(%r8), %xmm1			/* r */
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %r8
	decq	%r11
	jnz	.L3tp
.L3done:
	decq	%rbp
	jnz	.Liter
.Lend:
	vmovsd	24(%rsp), %xmm0			/* return rr */
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	cg, .-cg

/* ---------------- apply: v[c] = 6u[c] - neighbors ---------------- */
/* u in %rdi, v in %rsi, return addr in %rax.  i=%rcx j=%r8 k=%r9,
   temps %rdx %r10, strides %r13 (8*ny*nz) %r14 (8*nz), bound %r11 (nz). */
a_apply:
	xorl	%ecx, %ecx
	xorl	%r8d, %r8d
	xorl	%r9d, %r9d
	movq	48(%rsp), %r11
.Aelem:
	vmovsd	(%rdi), %xmm3
	vaddsd	%xmm3, %xmm3, %xmm4		/* 2u */
	vaddsd	%xmm4, %xmm3, %xmm3		/* 3u */
	vaddsd	%xmm3, %xmm3, %xmm3		/* 6u */
	/* i > 0 */
	testq	%rcx, %rcx
	jz	.Ano_ip
	movq	%rdi, %r10
	subq	%r13, %r10
	vmovsd	(%r10), %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
.Ano_ip:
	/* i < nx-1 */
	movq	0(%rsp), %rdx
	decq	%rdx
	cmpq	%rdx, %rcx
	jae	.Ano_im
	vmovsd	(%rdi, %r13), %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
.Ano_im:
	/* j > 0 */
	testq	%r8, %r8
	jz	.Ano_jp
	movq	%rdi, %r10
	subq	%r14, %r10
	vmovsd	(%r10), %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
.Ano_jp:
	/* j < ny-1 */
	movq	8(%rsp), %rdx
	decq	%rdx
	cmpq	%rdx, %r8
	jae	.Ano_jm
	vmovsd	(%rdi, %r14), %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
.Ano_jm:
	/* k > 0 */
	testq	%r9, %r9
	jz	.Ano_kp
	vmovsd	-8(%rdi), %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
.Ano_kp:
	/* k < nz-1 */
	movq	%r11, %rdx
	decq	%rdx
	cmpq	%rdx, %r9
	jae	.Ano_km
	vmovsd	8(%rdi), %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3
.Ano_km:
	vmovsd	%xmm3, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	incq	%r9
	cmpq	%r11, %r9
	jl	.Aelem
	xorl	%r9d, %r9d
	incq	%r8
	cmpq	8(%rsp), %r8
	jl	.Aelem
	xorl	%r8d, %r8d
	incq	%rcx
	cmpq	0(%rsp), %rcx
	jl	.Aelem
	jmp	*%rax

/* ---------------- dot: sum of a[i]*b[i] over n elements ---------------- */
a_dot:
	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r12, %r10
	shrq	$2, %r10			/* 4-wide blocks */
	movq	%r12, %r11
	andq	$3, %r11			/* tail */
	testq	%r10, %r10
	jz	.Dtail
.Dblk:
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %rdi
	addq	$32, %rsi
	decq	%r10
	jnz	.Dblk
.Dtail:
	vxorpd	%xmm3, %xmm3, %xmm3
	testq	%r11, %r11
	jz	.Dhsum
.Dtp:
	vmovsd	(%rdi), %xmm4
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%r11
	jnz	.Dtp
.Dhsum:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm0
	jmp	*%rax

	.section .note.GNU-stack,"",@progbits
