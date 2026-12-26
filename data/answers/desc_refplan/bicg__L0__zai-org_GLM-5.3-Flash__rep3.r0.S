	.text
	.globl	bicg
	.type	bicg, @function
/*
void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)

rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
*/
bicg:
	/* r10 = r (7th argument, on the stack) */
	mov	r10, [rsp+8]

	/* r11 = m & -4 (vectorizable column count) */
	mov	r11, rdi
	and	r11, -4

	/* ---- clear s ---- */
	vxorpd	ymm1, ymm1, ymm1	/* ymm1 = 0 (also xmm1 = 0) */
	xor	eax, eax
.Lclear_vec:
	cmp	rax, r11
	jae	.Lclear_scalar
	vmovupd	[rcx+rax*8], ymm1
	add	rax, 4
	jmp	.Lclear_vec
.Lclear_scalar:
	cmp	rax, rdi
	jae	.Lrows
	vmovsd	[rcx+rax*8], xmm1
	add	rax, 1
	jmp	.Lclear_scalar

	/* ---- main row loop (rsi = remaining rows) ---- */
.Lrows:
	xor	eax, eax		/* j = 0 */
	vxorpd	ymm2, ymm2, ymm2	/* q accumulator */
	vmovddup ymm3, qword ptr [r10]	/* ymm3 = r[i] in all lanes */

	/* vector part: j = 0..r11 step 4 */
.Lvec:
	cmp	rax, r11
	jae	.Lreduce
	vmovupd	ymm4, [rdx+rax*8]	/* A[i][j..j+3] */
	vmovupd	ymm5, [r9+rax*8]	/* p[j..j+3] */
	vmulpd	ymm6, ymm4, ymm5	/* A * p */
	vaddpd	ymm2, ymm2, ymm6	/* q[i] += A*p */
	vmulpd	ymm4, ymm4, ymm3	/* A * r[i] */
	vaddpd	ymm5, ymm4, [rcx+rax*8]	/* s[j..j+3] + A*r[i] */
	vmovupd	[rcx+rax*8], ymm5
	add	rax, 4
	jmp	.Lvec

	/* reduce ymm2 horizontal sum into xmm2 lane 0 */
.Lreduce:
	vextractf128 xmm0, ymm2, 0x1
	vaddpd	xmm0, xmm0, xmm2	/* (a0+a2, a1+a3) */
	vhaddpd	xmm2, xmm0, xmm0	/* lane0 = full sum */

	/* scalar tail: j = r11..m-1 */
.Ltail:
	cmp	rax, rdi
	jae	.Lstore_q
	vmovsd	xmm0, [rdx+rax*8]	/* A[i][j] */
	vmovsd	xmm1, [r9+rax*8]	/* p[j] */
	vmulsd	xmm1, xmm1, xmm0	/* A*p */
	vaddsd	xmm2, xmm2, xmm1	/* q[i] += A*p */
	vmulsd	xmm0, xmm0, xmm3	/* A*r[i] */
	vaddsd	xmm1, xmm0, [rcx+rax*8]	/* s[j] + A*r[i] */
	vmovsd	[rcx+rax*8], xmm1
	add	rax, 1
	jmp	.Ltail

.Lstore_q:
	vmovsd	[r8], xmm2		/* q[i] = sum */
	lea	rdx, [rdx+rdi*8]	/* A += m (next row) */
	add	r10, 8			/* r++ */
	add	r8, 8			/* q++ */
	dec	rsi
	jnz	.Lrows

	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
