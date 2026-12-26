/* cg: conjugate-gradient solver, x86-64 Linux GAS, AT&T syntax, SysV ABI.
 * Uses SSE2 only (scalar double ops) so FP results match the C reference
 * bit-for-bit (same operation order and rounding).
 * No external calls; apply/dot are internal (local) subroutines.
 */
	.section .rodata
	.align 8
.Lsix:
	.quad 0x4018000000000000        /* 6.0 */

	.text
	.globl cg
	.type cg,@function
cg:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15
	sub $40,%rsp                    /* slots: 0=rr, 8=iters left, 16=b */

	/* args: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, [rsp+96]=work */
	mov %rdi,%rbx                   /* nx */
	mov %rsi,%rbp                   /* ny */
	mov %rdx,%r12                   /* nz */
	mov %rbx,%rax
	imul %rbp,%rax
	imul %r12,%rax                  /* n = nx*ny*nz */
	mov %rax,%r13                   /* n */
	mov %r9,%r14                    /* x */
	mov 96(%rsp),%r15               /* work */
	mov %r8,16(%rsp)                /* b */
	mov %rcx,8(%rsp)                /* iteration counter */

	/* apply(nx,ny,nz,x,q) */
	mov %r13,%rax
	shl $3,%rax                     /* 8n */
	lea (%r15,%rax,2),%rsi          /* q = work + 2n */
	mov %r14,%rdi                   /* u = x */
	mov %rbx,%rdx
	mov %rbp,%rcx
	mov %r12,%r8
	call .Lapply

	/* r[i] = b[i]-q[i]; p[i] = r[i] */
	mov 16(%rsp),%rdi               /* b */
	mov %r13,%rax
	shl $3,%rax
	lea (%r15,%rax,2),%rsi          /* q */
	mov %r15,%rcx                   /* r = work */
	lea (%r15,%rax,1),%rdx          /* p = work + n */
	mov %r13,%r8
.Linit:
	movsd (%rsi),%xmm0
	movsd (%rdi),%xmm1
	subsd %xmm0,%xmm1               /* b - q */
	movsd %xmm1,(%rcx)              /* r[i] */
	movsd %xmm1,(%rdx)              /* p[i] */
	add $8,%rdi
	add $8,%rsi
	add $8,%rcx
	add $8,%rdx
	dec %r8
	jnz .Linit

	/* rr = dot(n,r,r) */
	mov %r13,%rdi
	mov %r15,%rsi
	mov %r15,%rdx
	call .Ldot
	movsd %xmm0,(%rsp)              /* rr */

.Liter:
	cmpq $0,8(%rsp)
	je .Ldone
	decq 8(%rsp)

	/* apply(nx,ny,nz,p,q) */
	mov %r13,%rax
	shl $3,%rax
	lea (%r15,%rax,1),%rdi          /* p */
	lea (%r15,%rax,2),%rsi          /* q */
	mov %rbx,%rdx
	mov %rbp,%rcx
	mov %r12,%r8
	call .Lapply

	/* alpha = rr / dot(n,p,q) */
	mov %r13,%rax
	shl $3,%rax
	lea (%r15,%rax,1),%rsi          /* p */
	lea (%r15,%rax,2),%rdx          /* q */
	mov %r13,%rdi
	call .Ldot
	movsd (%rsp),%xmm1              /* rr */
	divsd %xmm0,%xmm1               /* alpha */

	/* x[i] += alpha*p[i]; r[i] -= alpha*q[i] */
	mov %r14,%rdi                   /* x */
	lea (%r15,%rax,1),%rsi          /* p */
	lea (%r15,%rax,2),%rcx          /* q */
	mov %r15,%rdx                   /* r */
	mov %r13,%r8
.Lupd1:
	movsd (%rsi),%xmm2              /* p[i] */
	mulsd %xmm1,%xmm2               /* alpha*p */
	movsd (%rdi),%xmm3              /* x[i] */
	addsd %xmm2,%xmm3
	movsd %xmm3,(%rdi)
	movsd (%rcx),%xmm2              /* q[i] */
	mulsd %xmm1,%xmm2               /* alpha*q */
	movsd (%rdx),%xmm3              /* r[i] */
	subsd %xmm2,%xmm3
	movsd %xmm3,(%rdx)
	add $8,%rdi
	add $8,%rsi
	add $8,%rdx
	add $8,%rcx
	dec %r8
	jnz .Lupd1

	/* rr_new = dot(n,r,r) */
	mov %r13,%rdi
	mov %r15,%rsi
	mov %r15,%rdx
	call .Ldot
	/* beta = rr_new / rr ; then rr = rr_new
	 * (must load the OLD rr before overwriting the stack slot) */
	movsd (%rsp),%xmm1              /* rr_old */
	movsd %xmm0,(%rsp)              /* rr = rr_new */
	divsd %xmm1,%xmm0               /* beta = rr_new / rr_old */
	movsd %xmm0,%xmm1

	/* p[i] = r[i] + beta*p[i] */
	mov %r13,%rax
	shl $3,%rax
	lea (%r15,%rax,1),%rdi          /* p */
	mov %r15,%rsi                   /* r */
	mov %r13,%r8
.Lupd2:
	movsd (%rdi),%xmm2              /* p[i] */
	mulsd %xmm1,%xmm2               /* beta*p */
	movsd (%rsi),%xmm3              /* r[i] */
	addsd %xmm2,%xmm3
	movsd %xmm3,(%rdi)
	add $8,%rdi
	add $8,%rsi
	dec %r8
	jnz .Lupd2

	jmp .Liter

.Ldone:
	movsd (%rsp),%xmm0              /* return rr */
	add $40,%rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size cg,.-cg

/* apply: rdi=u, rsi=v, rdx=nx, rcx=ny, r8=nz
 * clobbers rax; saves rbx, rbp, r9, r10, r11
 * rbx = di (8*ny*nz), rbp = dz (8*nz), r9/r10/r11 = i/j/k counters */
.Lapply:
	push %rbx
	push %rbp
	push %r9
	push %r10
	push %r11

	mov %r8,%rax
	shl $3,%rax
	mov %rax,%rbp                   /* dz = 8*nz */
	imul %rcx,%rax
	mov %rax,%rbx                   /* di = 8*ny*nz */

	xor %r9d,%r9d                   /* i = 0 */
	xor %r10d,%r10d                 /* j = 0 */
	xor %r11d,%r11d                 /* k = 0 */
	movsd .Lsix(%rip),%xmm1

.Lkloop:
	movsd (%rdi),%xmm0              /* u[c] */
	mulsd %xmm1,%xmm0               /* 6.0*u[c] */
	/* if (i > 0) s -= u[c - ny*nz] */
	test %r9,%r9
	jz .Lsi1
	mov %rdi,%rax
	sub %rbx,%rax
	subsd (%rax),%xmm0
.Lsi1:
	/* if (i < nx-1) s -= u[c + ny*nz] */
	lea -1(%rdx),%rax
	cmp %rax,%r9
	je .Lsi2
	mov %rdi,%rax
	add %rbx,%rax
	subsd (%rax),%xmm0
.Lsi2:
	/* if (j > 0) s -= u[c - nz] */
	test %r10,%r10
	jz .Lsj1
	mov %rdi,%rax
	sub %rbp,%rax
	subsd (%rax),%xmm0
.Lsj1:
	/* if (j < ny-1) s -= u[c + nz] */
	lea -1(%rcx),%rax
	cmp %rax,%r10
	je .Lsj2
	mov %rdi,%rax
	add %rbp,%rax
	subsd (%rax),%xmm0
.Lsj2:
	/* if (k > 0) s -= u[c - 1] */
	test %r11,%r11
	jz .Lsk1
	mov %rdi,%rax
	sub $8,%rax
	subsd (%rax),%xmm0
.Lsk1:
	/* if (k < nz-1) s -= u[c + 1] */
	lea -1(%r8),%rax
	cmp %rax,%r11
	je .Lsk2
	mov %rdi,%rax
	add $8,%rax
	subsd (%rax),%xmm0
.Lsk2:
	movsd %xmm0,(%rsi)              /* v[c] */

	add $8,%rdi
	add $8,%rsi
	inc %r11
	cmp %r8,%r11
	jb .Lkloop                      /* k < nz */
	xor %r11d,%r11d
	inc %r10
	cmp %rcx,%r10
	jb .Lkloop                      /* j < ny */
	xor %r10d,%r10d
	inc %r9
	cmp %rdx,%r9
	jb .Lkloop                      /* i < nx */

	pop %r11
	pop %r10
	pop %r9
	pop %rbp
	pop %rbx
	ret

/* dot: rdi=n, rsi=a, rdx=b -> xmm0 = sum a[i]*b[i] (sequential order)
 * clobbers rdi, rsi, rdx, xmm0, xmm1 */
.Ldot:
	xorps %xmm0,%xmm0
	test %rdi,%rdi
	jle .Ldot_done
.Ldloop:
	movsd (%rsi),%xmm1
	mulsd (%rdx),%xmm1
	addsd %xmm1,%xmm0
	add $8,%rsi
	add $8,%rdx
	dec %rdi
	jnz .Ldloop
.Ldot_done:
	ret
