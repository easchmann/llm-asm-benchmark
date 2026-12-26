/* gemver — x86-64 GNU assembler, AT&T syntax, System V ABI.
   AVX2 + FMA3, no calls, no AVX-512. */

	.text
	.globl gemver
	.p2align 4
gemver:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $16, %rsp

	/* Scratch slots: 0(%rsp) = alpha, 8(%rsp) = beta*y[j] broadcast value */
	/* Stack args (after 6 pushes + 16 + return address):              */
	/*   w = 72(%rsp), x = 80(%rsp), y = 88(%rsp), z = 96(%rsp)        */

	/* Register map:
	   %r12 = n, %r13 = A, %r11 = n & ~3 (vector length)
	   %r10 = current row base, %rsi = outer loop index, %rax = inner index
	   phase 1: %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
	   phase 2: %r14 = x, %r15 = y;  phase 3: %r14 = x, %rbx = w
	   %ymm13 = alpha broadcast, %xmm15 = beta */

	movq %rdi, %r12			/* n */
	movq %rsi, %r13			/* A */
	vmovapd %xmm1, %xmm15		/* beta */
	vmovsd %xmm0, (%rsp)
	vbroadcastsd (%rsp), %ymm13	/* alpha broadcast */
	movq %r12, %r11
	andq $-4, %r11			/* r11 = n & ~3 */

/* ---------------- Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ------ */
	xorl %esi, %esi			/* i = 0 */
.Lp1_i:
	movq %rsi, %rax
	imulq %r12, %rax		/* i*n */
	leaq (%r13,%rax,8), %r10	/* row pointer: A + i*n */
	vbroadcastsd (%rdx,%rsi,8), %ymm2	/* u1[i] in all lanes */
	vbroadcastsd (%r8,%rsi,8), %ymm3	/* u2[i] in all lanes */
	xorl %eax, %eax			/* j = 0 */
.Lp1_vec:
	cmpq %r11, %rax
	jae .Lp1_tail
	vmovupd (%r10,%rax,8), %ymm0
	vfmadd231pd (%rcx,%rax,8), %ymm2, %ymm0	/* += u1[i]*v1[j..] */
	vfmadd231pd (%r9,%rax,8), %ymm3, %ymm0	/* += u2[i]*v2[j..] */
	vmovupd %ymm0, (%r10,%rax,8)
	addq $4, %rax
	jmp .Lp1_vec
.Lp1_tail:
	cmpq %r12, %rax
	jae .Lp1_next
.Lp1_tloop:
	vmovsd (%r10,%rax,8), %xmm0
	vfmadd231sd (%rcx,%rax,8), %xmm2, %xmm0
	vfmadd231sd (%r9,%rax,8), %xmm3, %xmm0
	vmovsd %xmm0, (%r10,%rax,8)
	incq %rax
	cmpq %r12, %rax
	jb .Lp1_tloop
.Lp1_next:
	incq %rsi
	cmpq %r12, %rsi
	jb .Lp1_i

/* ---------------- Phase 2: x[i] += beta * (A^T y)[i];  x[i] += z[i] --
   Row-wise: for each j, x[i] += (beta*y[j]) * A[j][i]. ---------------- */
	movq 80(%rsp), %r14		/* x */
	movq 88(%rsp), %r15		/* y */
	xorl %esi, %esi			/* j = 0 */
.Lp2_j:
	vmulsd (%r15,%rsi,8), %xmm15, %xmm0	/* t = beta * y[j] */
	vmovsd %xmm0, 8(%rsp)
	vbroadcastsd 8(%rsp), %ymm0		/* t broadcast */
	movq %rsi, %rax
	imulq %r12, %rax
	leaq (%r13,%rax,8), %r10	/* row pointer: A + j*n */
	xorl %eax, %eax			/* i = 0 */
.Lp2_vec:
	cmpq %r11, %rax
	jae .Lp2_tail
	vmovupd (%r14,%rax,8), %ymm1
	vfmadd231pd (%r10,%rax,8), %ymm0, %ymm1	/* += t * A[j][i..] */
	vmovupd %ymm1, (%r14,%rax,8)
	addq $4, %rax
	jmp .Lp2_vec
.Lp2_tail:
	cmpq %r12, %rax
	jae .Lp2_next
.Lp2_tloop:
	vmovsd (%r14,%rax,8), %xmm1
	vfmadd231sd (%r10,%rax,8), %xmm0, %xmm1
	vmovsd %xmm1, (%r14,%rax,8)
	incq %rax
	cmpq %r12, %rax
	jb .Lp2_tloop
.Lp2_next:
	incq %rsi
	cmpq %r12, %rsi
	jb .Lp2_j

	/* x[i] += z[i] */
	movq 96(%rsp), %rcx		/* z */
	xorl %eax, %eax
.Lz_vec:
	cmpq %r11, %rax
	jae .Lz_tail
	vmovupd (%r14,%rax,8), %ymm0
	vaddpd (%rcx,%rax,8), %ymm0, %ymm0
	vmovupd %ymm0, (%r14,%rax,8)
	addq $4, %rax
	jmp .Lz_vec
.Lz_tail:
	cmpq %r12, %rax
	jae .Lp3_start
.Lz_tloop:
	vmovsd (%r14,%rax,8), %xmm0
	vaddsd (%rcx,%rax,8), %xmm0, %xmm0
	vmovsd %xmm0, (%r14,%rax,8)
	incq %rax
	cmpq %r12, %rax
	jb .Lz_tloop

/* ---------------- Phase 3: w[i] += alpha * sum_j A[i][j] * x[j] ----- */
.Lp3_start:
	movq 72(%rsp), %rbx		/* w */
	xorl %esi, %esi			/* i = 0 */
.Lp3_i:
	movq %rsi, %rax
	imulq %r12, %rax
	leaq (%r13,%rax,8), %r10	/* row pointer: A + i*n */
	vxorpd %ymm1, %ymm1, %ymm1	/* vector accumulator */
	vxorpd %xmm2, %xmm2, %xmm2	/* scalar accumulator (tail) */
	xorl %eax, %eax			/* j = 0 */
.Lp3_vec:
	cmpq %r11, %rax
	jae .Lp3_tail
	vmulpd (%r10,%rax,8), %ymm13, %ymm0	/* alpha * A[i][j..j+3] */
	vfmadd231pd (%r14,%rax,8), %ymm0, %ymm1	/* acc += ... * x[j..] */
	addq $4, %rax
	jmp .Lp3_vec
.Lp3_tail:
	cmpq %r12, %rax
	jae .Lp3_red
.Lp3_tloop:
	vmulsd (%r10,%rax,8), %xmm13, %xmm0	/* alpha * A[i][j] */
	vfmadd231sd (%r14,%rax,8), %xmm0, %xmm2	/* sacc += ... * x[j] */
	incq %rax
	cmpq %r12, %rax
	jb .Lp3_tloop
.Lp3_red:
	/* horizontal sum of ymm1 into xmm0 low lane */
	vextractf128 $1, %ymm1, %xmm0
	vaddpd %xmm1, %xmm0, %xmm0	/* {l0+h0, l1+h1} */
	vpermilpd $1, %xmm0, %xmm1	/* {l1+h1, l0+h0} */
	vaddsd %xmm1, %xmm0, %xmm0	/* full sum in low lane */
	/* w[i] += sum + scalar-tail + original w[i] */
	vaddsd %xmm0, %xmm2, %xmm2
	vaddsd (%rbx,%rsi,8), %xmm2, %xmm2
	vmovsd %xmm2, (%rbx,%rsi,8)
	incq %rsi
	cmpq %r12, %rsi
	jb .Lp3_i

	vzeroupper
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.section .note.GNU-stack,"",@progbits
