	.text
	.globl spark_faceflux
	.type spark_faceflux,@function

.macro CHKZ off
	movsd	\off(%rsp),%xmm1
	movsd	(%rsp),%xmm0
	ucomisd	%xmm1,%xmm0
	jbe	1f
	xorpd	%xmm2,%xmm2
	ucomisd	%xmm2,%xmm1
	ja	.Lzero
1:
.endm

.macro COPYTO src
	lea	\src(%rsp),%rdi
	lea	160(%rsp),%rsi
	call	.Lcopy5
.endm

.macro STAR sb, eo, so, fo
	movsd	\so(%rsp),%xmm0
	movsd	312(%rsp),%xmm1
	movsd	\sb+8(%rsp),%xmm2
	movapd	%xmm0,%xmm3
	subsd	%xmm2,%xmm3
	subsd	%xmm1,%xmm0
	movsd	\sb(%rsp),%xmm4
	mulsd	%xmm3,%xmm4
	divsd	%xmm0,%xmm4
	movsd	\eo(%rsp),%xmm5
	mulsd	%xmm3,%xmm5
	movsd	320(%rsp),%xmm6
	mulsd	%xmm1,%xmm6
	addsd	%xmm6,%xmm5
	movsd	\sb+32(%rsp),%xmm6
	mulsd	%xmm2,%xmm6
	subsd	%xmm6,%xmm5
	divsd	%xmm0,%xmm5
	movsd	\so(%rsp),%xmm7
	movapd	%xmm4,%xmm6
	subsd	\sb(%rsp),%xmm6
	mulsd	%xmm7,%xmm6
	addsd	\fo(%rsp),%xmm6
	movsd	%xmm6,160(%rsp)
	movapd	%xmm4,%xmm6
	mulsd	%xmm1,%xmm6
	movsd	\sb(%rsp),%xmm8
	mulsd	%xmm2,%xmm8
	subsd	%xmm8,%xmm6
	mulsd	%xmm7,%xmm6
	addsd	\fo+8(%rsp),%xmm6
	movsd	%xmm6,168(%rsp)
	movapd	%xmm4,%xmm6
	movsd	\sb+16(%rsp),%xmm8
	mulsd	%xmm8,%xmm6
	mulsd	\sb(%rsp),%xmm8
	subsd	%xmm8,%xmm6
	mulsd	%xmm7,%xmm6
	addsd	\fo+16(%rsp),%xmm6
	movsd	%xmm6,176(%rsp)
	movapd	%xmm4,%xmm6
	movsd	\sb+24(%rsp),%xmm8
	mulsd	%xmm8,%xmm6
	mulsd	\sb(%rsp),%xmm8
	subsd	%xmm8,%xmm6
	mulsd	%xmm7,%xmm6
	addsd	\fo+24(%rsp),%xmm6
	movsd	%xmm6,184(%rsp)
	movapd	%xmm5,%xmm6
	subsd	\eo(%rsp),%xmm6
	mulsd	%xmm7,%xmm6
	addsd	\fo+32(%rsp),%xmm6
	movsd	%xmm6,192(%rsp)
.endm

spark_faceflux:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$512,%rsp
	mov	%rdi,%r12
	mov	%rsi,%r13
	mov	%rdx,%r14
	mov	%rcx,%r15
	mov	%r8,%rbx
	movsd	%xmm0,(%rsp)
	movsd	%xmm1,8(%rsp)
	movsd	%xmm2,16(%rsp)
	movsd	%xmm3,24(%rsp)
	xor	%ebp,%ebp
.Lloop:
	lea	3(%rbp),%rax
	imul	$56,%rax,%rax
	lea	(%r13,%rax),%rdi
	lea	32(%rsp),%rsi
	xor	%edx,%edx
	call	.Lcellrecon
	lea	3(%rbp),%rax
	imul	$56,%rax,%rax
	lea	56(%r13,%rax),%rdi
	lea	96(%rsp),%rsi
	mov	$1,%edx
	call	.Lcellrecon
	/* floors */
	movsd	8(%rsp),%xmm0
	maxsd	32(%rsp),%xmm0
	movsd	%xmm0,32(%rsp)
	movsd	8(%rsp),%xmm0
	maxsd	96(%rsp),%xmm0
	movsd	%xmm0,96(%rsp)
	movsd	16(%rsp),%xmm0
	maxsd	64(%rsp),%xmm0
	movsd	%xmm0,64(%rsp)
	movsd	16(%rsp),%xmm0
	maxsd	128(%rsp),%xmm0
	movsd	%xmm0,128(%rsp)
	/* H and hybrid */
	mov	(%r14,%rbp,8),%rax
	or	8(%r14,%rbp,8),%rax
	xor	%ecx,%ecx
	test	%rax,%rax
	setne	%cl
	and	%r15,%rcx
	mov	%rcx,496(%rsp)
	CHKZ	32
	CHKZ	96
	CHKZ	64
	CHKZ	128
	/* wave speeds */
	movsd	72(%rsp),%xmm0
	mulsd	64(%rsp),%xmm0
	divsd	32(%rsp),%xmm0
	sqrtsd	%xmm0,%xmm0
	movsd	136(%rsp),%xmm1
	mulsd	128(%rsp),%xmm1
	divsd	96(%rsp),%xmm1
	sqrtsd	%xmm1,%xmm1
	movsd	40(%rsp),%xmm2
	subsd	%xmm0,%xmm2
	movsd	104(%rsp),%xmm3
	subsd	%xmm1,%xmm3
	minsd	%xmm3,%xmm2
	movsd	%xmm2,200(%rsp)
	movsd	40(%rsp),%xmm2
	addsd	%xmm0,%xmm2
	movsd	104(%rsp),%xmm3
	addsd	%xmm1,%xmm3
	maxsd	%xmm3,%xmm2
	movsd	%xmm2,208(%rsp)
	/* U and F */
	lea	32(%rsp),%rdi
	lea	328(%rsp),%rsi
	call	.Lwvec
	lea	96(%rsp),%rdi
	lea	368(%rsp),%rsi
	call	.Lwvec
	lea	32(%rsp),%rdi
	lea	232(%rsp),%rsi
	lea	328(%rsp),%rdx
	call	.Lphys
	lea	96(%rsp),%rdi
	lea	272(%rsp),%rsi
	lea	368(%rsp),%rdx
	call	.Lphys
	cmpq	$0,496(%rsp)
	jne	.Lhll
	/* HLLC */
	movsd	200(%rsp),%xmm0
	xorpd	%xmm1,%xmm1
	ucomisd	%xmm1,%xmm0
	jae	.Lcopyfl
	movsd	200(%rsp),%xmm0
	subsd	40(%rsp),%xmm0
	movsd	208(%rsp),%xmm1
	subsd	104(%rsp),%xmm1
	movsd	32(%rsp),%xmm2
	mulsd	%xmm0,%xmm2
	movsd	96(%rsp),%xmm3
	mulsd	%xmm1,%xmm3
	movapd	%xmm3,%xmm4
	subsd	%xmm2,%xmm4
	movapd	%xmm3,%xmm5
	mulsd	104(%rsp),%xmm5
	movapd	%xmm2,%xmm6
	mulsd	40(%rsp),%xmm6
	subsd	%xmm6,%xmm5
	addsd	64(%rsp),%xmm5
	subsd	128(%rsp),%xmm5
	divsd	%xmm4,%xmm5
	movsd	%xmm5,312(%rsp)
	movapd	%xmm5,%xmm6
	subsd	40(%rsp),%xmm6
	mulsd	%xmm2,%xmm6
	addsd	64(%rsp),%xmm6
	movsd	%xmm6,320(%rsp)
	xorpd	%xmm1,%xmm1
	movsd	312(%rsp),%xmm0
	ucomisd	%xmm1,%xmm0
	jae	.LstarL
	movsd	208(%rsp),%xmm0
	ucomisd	%xmm1,%xmm0
	jae	.LstarR
	COPYTO	272
	jmp	.Lvisc
.LstarL:
	STAR	32, 360, 200, 232
	jmp	.Lvisc
.LstarR:
	STAR	96, 400, 208, 272
	jmp	.Lvisc
.Lcopyfl:
	COPYTO	232
	jmp	.Lvisc
.Lhll:
	movsd	200(%rsp),%xmm0
	xorpd	%xmm1,%xmm1
	ucomisd	%xmm1,%xmm0
	ja	.Lcopyfl
	movsd	208(%rsp),%xmm2
	ucomisd	%xmm2,%xmm1
	ja	.Lhllr
	xor	%eax,%eax
1:
	movsd	208(%rsp),%xmm0
	movsd	200(%rsp),%xmm1
	movapd	%xmm0,%xmm2
	mulsd	232(%rsp,%rax),%xmm2
	movapd	%xmm1,%xmm3
	mulsd	272(%rsp,%rax),%xmm3
	subsd	%xmm3,%xmm2
	movapd	%xmm0,%xmm3
	mulsd	%xmm1,%xmm3
	movsd	368(%rsp,%rax),%xmm4
	subsd	328(%rsp,%rax),%xmm4
	mulsd	%xmm4,%xmm3
	addsd	%xmm3,%xmm2
	subsd	%xmm1,%xmm0
	divsd	%xmm0,%xmm2
	movsd	%xmm2,160(%rsp,%rax)
	add	$8,%rax
	cmp	$40,%rax
	jne	1b
	jmp	.Lvisc
.Lhllr:
	COPYTO	272
	jmp	.Lvisc
.Lzero:
	movq	$0,160(%rsp)
	movq	$0,168(%rsp)
	movq	$0,176(%rsp)
	movq	$0,184(%rsp)
	movq	$0,192(%rsp)
.Lvisc:
	lea	3(%rbp),%rax
	imul	$56,%rax,%rax
	lea	(%r13,%rax),%rdi
	lea	408(%rsp),%rsi
	call	.Lwvec
	add	$56,%rdi
	lea	448(%rsp),%rsi
	call	.Lwvec
	movsd	-48(%rdi),%xmm0
	subsd	8(%rdi),%xmm0
	xorpd	%xmm1,%xmm1
	maxsd	%xmm1,%xmm0
	mulsd	24(%rsp),%xmm0
	lea	(%rbp,%rbp,4),%rax
	lea	(%rbx,%rax,8),%r10
	xor	%ecx,%ecx
1:
	movsd	408(%rsp,%rcx),%xmm1
	subsd	448(%rsp,%rcx),%xmm1
	mulsd	%xmm0,%xmm1
	addsd	160(%rsp,%rcx),%xmm1
	movsd	%xmm1,(%r10,%rcx)
	add	$8,%rcx
	cmp	$40,%rcx
	jne	1b
	inc	%rbp
	cmp	%r12,%rbp
	jle	.Lloop
	add	$512,%rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/* copy 5 doubles rdi -> rsi */
.Lcopy5:
	xor	%eax,%eax
1:
	mov	(%rdi,%rax),%rcx
	mov	%rcx,(%rsi,%rax)
	add	$8,%rax
	cmp	$40,%rax
	jne	1b
	ret

/* rdi = state(7), rsi = dest(5): rho, rho*vel, E */
.Lwvec:
	movsd	(%rdi),%xmm0
	movsd	8(%rdi),%xmm1
	movsd	16(%rdi),%xmm2
	movsd	24(%rdi),%xmm3
	movapd	%xmm1,%xmm4
	mulsd	%xmm1,%xmm4
	movapd	%xmm2,%xmm5
	mulsd	%xmm2,%xmm5
	addsd	%xmm5,%xmm4
	movapd	%xmm3,%xmm5
	mulsd	%xmm3,%xmm5
	addsd	%xmm5,%xmm4
	movapd	%xmm0,%xmm5
	mulsd	HALF(%rip),%xmm5
	mulsd	%xmm4,%xmm5
	addsd	48(%rdi),%xmm5
	mulsd	%xmm0,%xmm1
	mulsd	%xmm0,%xmm2
	mulsd	%xmm0,%xmm3
	movsd	%xmm0,(%rsi)
	movsd	%xmm1,8(%rsi)
	movsd	%xmm2,16(%rsi)
	movsd	%xmm3,24(%rsi)
	movsd	%xmm5,32(%rsi)
	ret

/* rdi = state, rsi = flux dest, rdx = U array */
.Lphys:
	movsd	(%rdi),%xmm0
	mulsd	8(%rdi),%xmm0
	movsd	%xmm0,(%rsi)
	movapd	%xmm0,%xmm1
	mulsd	8(%rdi),%xmm1
	addsd	32(%rdi),%xmm1
	movsd	%xmm1,8(%rsi)
	movapd	%xmm0,%xmm1
	mulsd	16(%rdi),%xmm1
	movsd	%xmm1,16(%rsi)
	movapd	%xmm0,%xmm1
	mulsd	24(%rdi),%xmm1
	movsd	%xmm1,24(%rsi)
	movsd	32(%rdx),%xmm1
	addsd	32(%rdi),%xmm1
	mulsd	8(%rdi),%xmm1
	movsd	%xmm1,32(%rsi)
	ret

/* rdi = cell ptr -> xmm0 = ftilde (uses xmm0-5) */
.Lftilde:
	movsd	ABSM(%rip),%xmm5
	movsd	88(%rdi),%xmm1
	subsd	-24(%rdi),%xmm1
	andpd	%xmm5,%xmm1
	movsd	144(%rdi),%xmm2
	subsd	-80(%rdi),%xmm2
	andpd	%xmm5,%xmm2
	maxsd	ETA(%rip),%xmm2
	movapd	%xmm1,%xmm3
	divsd	%xmm2,%xmm3
	movsd	C085(%rip),%xmm0
	subsd	%xmm3,%xmm0
	movsd	C085(%rip),%xmm4
	subsd	C075(%rip),%xmm4
	divsd	%xmm4,%xmm0
	minsd	ONE(%rip),%xmm0
	xorpd	%xmm4,%xmm4
	maxsd	%xmm4,%xmm0
	movsd	40(%rdi),%xmm2
	mulsd	32(%rdi),%xmm2
	divsd	%xmm2,%xmm1
	movsd	C075(%rip),%xmm2
	subsd	%xmm1,%xmm2
	movsd	C075(%rip),%xmm3
	subsd	C025(%rip),%xmm3
	divsd	%xmm3,%xmm2
	minsd	ONE(%rip),%xmm2
	maxsd	%xmm2,%xmm0
	movsd	-48(%rdi),%xmm3
	movsd	64(%rdi),%xmm4
	ucomisd	%xmm4,%xmm3
	ja	1f
	movsd	ONE(%rip),%xmm0
1:
	ret

/* rdi = cell ptr, rsi = out(7), edx = 0 plus / 1 minus */
.Lcellrecon:
	mov	%rdi,%r9
	sub	$56,%rdi
	call	.Lftilde
	movapd	%xmm0,%xmm15
	add	$56,%rdi
	call	.Lftilde
	minsd	%xmm0,%xmm15
	add	$56,%rdi
	call	.Lftilde
	minsd	%xmm0,%xmm15
	mov	%r9,%rdi
	xor	%eax,%eax
.Lrv:
	movsd	-112(%rdi,%rax),%xmm0
	movsd	-56(%rdi,%rax),%xmm1
	movsd	(%rdi,%rax),%xmm2
	movsd	56(%rdi,%rax),%xmm3
	movsd	112(%rdi,%rax),%xmm4
	/* beta1 */
	movapd	%xmm0,%xmm5
	movapd	%xmm1,%xmm6
	addsd	%xmm6,%xmm6
	subsd	%xmm6,%xmm5
	addsd	%xmm2,%xmm5
	movapd	%xmm1,%xmm7
	mulsd	C4(%rip),%xmm7
	movapd	%xmm0,%xmm6
	subsd	%xmm7,%xmm6
	movapd	%xmm2,%xmm7
	mulsd	C3(%rip),%xmm7
	addsd	%xmm7,%xmm6
	mulsd	%xmm5,%xmm5
	mulsd	C1312(%rip),%xmm5
	mulsd	%xmm6,%xmm6
	mulsd	C025(%rip),%xmm6
	addsd	%xmm6,%xmm5
	/* beta2 */
	movapd	%xmm1,%xmm6
	movapd	%xmm2,%xmm7
	addsd	%xmm7,%xmm7
	subsd	%xmm7,%xmm6
	addsd	%xmm3,%xmm6
	movapd	%xmm1,%xmm7
	subsd	%xmm3,%xmm7
	mulsd	%xmm6,%xmm6
	mulsd	C1312(%rip),%xmm6
	mulsd	%xmm7,%xmm7
	mulsd	C025(%rip),%xmm7
	addsd	%xmm7,%xmm6
	/* beta3 */
	movapd	%xmm2,%xmm7
	movapd	%xmm3,%xmm8
	addsd	%xmm8,%xmm8
	subsd	%xmm8,%xmm7
	addsd	%xmm4,%xmm7
	movapd	%xmm2,%xmm8
	mulsd	C3(%rip),%xmm8
	movapd	%xmm3,%xmm9
	mulsd	C4(%rip),%xmm9
	subsd	%xmm9,%xmm8
	addsd	%xmm4,%xmm8
	mulsd	%xmm7,%xmm7
	mulsd	C1312(%rip),%xmm7
	mulsd	%xmm8,%xmm8
	mulsd	C025(%rip),%xmm8
	addsd	%xmm8,%xmm7
	/* tau */
	movsd	ABSM(%rip),%xmm14
	movapd	%xmm5,%xmm8
	subsd	%xmm7,%xmm8
	andpd	%xmm14,%xmm8
	addsd	EPS(%rip),%xmm5
	movapd	%xmm8,%xmm9
	divsd	%xmm5,%xmm9
	addsd	ONE(%rip),%xmm9
	addsd	EPS(%rip),%xmm6
	movapd	%xmm8,%xmm10
	divsd	%xmm6,%xmm10
	addsd	ONE(%rip),%xmm10
	addsd	EPS(%rip),%xmm7
	movapd	%xmm8,%xmm11
	divsd	%xmm7,%xmm11
	addsd	ONE(%rip),%xmm11
	/* P1 */
	movapd	%xmm0,%xmm5
	mulsd	C13(%rip),%xmm5
	movapd	%xmm1,%xmm12
	mulsd	C76(%rip),%xmm12
	subsd	%xmm12,%xmm5
	movapd	%xmm2,%xmm12
	mulsd	C116(%rip),%xmm12
	addsd	%xmm12,%xmm5
	/* P2 */
	movapd	%xmm2,%xmm6
	mulsd	C56(%rip),%xmm6
	movapd	%xmm1,%xmm12
	mulsd	C16(%rip),%xmm12
	subsd	%xmm12,%xmm6
	movapd	%xmm3,%xmm12
	mulsd	C13(%rip),%xmm12
	addsd	%xmm12,%xmm6
	/* P3 */
	movapd	%xmm2,%xmm7
	mulsd	C13(%rip),%xmm7
	movapd	%xmm3,%xmm12
	mulsd	C56(%rip),%xmm12
	addsd	%xmm12,%xmm7
	movapd	%xmm4,%xmm12
	mulsd	C16(%rip),%xmm12
	subsd	%xmm12,%xmm7
	/* plus weights */
	movapd	%xmm9,%xmm12
	mulsd	G01(%rip),%xmm12
	movapd	%xmm10,%xmm13
	mulsd	G06(%rip),%xmm13
	movapd	%xmm11,%xmm8
	mulsd	G03(%rip),%xmm8
	movapd	%xmm12,%xmm14
	addsd	%xmm13,%xmm14
	addsd	%xmm8,%xmm14
	divsd	%xmm14,%xmm12
	divsd	%xmm14,%xmm13
	divsd	%xmm14,%xmm8
	mulsd	%xmm5,%xmm12
	mulsd	%xmm6,%xmm13
	mulsd	%xmm7,%xmm8
	addsd	%xmm13,%xmm12
	addsd	%xmm8,%xmm12
	/* M1 */
	movapd	%xmm1,%xmm5
	mulsd	C56(%rip),%xmm5
	movapd	%xmm0,%xmm13
	mulsd	C16(%rip),%xmm13
	subsd	%xmm13,%xmm5
	movapd	%xmm2,%xmm13
	mulsd	C13(%rip),%xmm13
	addsd	%xmm13,%xmm5
	/* M2 */
	movapd	%xmm1,%xmm6
	mulsd	C13(%rip),%xmm6
	movapd	%xmm2,%xmm13
	mulsd	C56(%rip),%xmm13
	addsd	%xmm13,%xmm6
	movapd	%xmm3,%xmm13
	mulsd	C16(%rip),%xmm13
	subsd	%xmm13,%xmm6
	/* M3 */
	movapd	%xmm2,%xmm7
	mulsd	C116(%rip),%xmm7
	movapd	%xmm3,%xmm13
	mulsd	C76(%rip),%xmm13
	subsd	%xmm13,%xmm7
	movapd	%xmm4,%xmm13
	mulsd	C13(%rip),%xmm13
	addsd	%xmm13,%xmm7
	/* minus weights */
	movapd	%xmm9,%xmm13
	mulsd	G03(%rip),%xmm13
	movapd	%xmm10,%xmm8
	mulsd	G06(%rip),%xmm8
	movapd	%xmm11,%xmm14
	mulsd	G01(%rip),%xmm14
	movapd	%xmm13,%xmm0
	addsd	%xmm8,%xmm0
	addsd	%xmm14,%xmm0
	divsd	%xmm0,%xmm13
	divsd	%xmm0,%xmm8
	divsd	%xmm0,%xmm14
	mulsd	%xmm5,%xmm13
	mulsd	%xmm6,%xmm8
	mulsd	%xmm7,%xmm14
	addsd	%xmm8,%xmm13
	addsd	%xmm14,%xmm13
	/* blend with flattening */
	movsd	ONE(%rip),%xmm0
	subsd	%xmm15,%xmm0
	movapd	%xmm2,%xmm1
	mulsd	%xmm0,%xmm1
	mulsd	%xmm15,%xmm12
	addsd	%xmm1,%xmm12
	mulsd	%xmm15,%xmm13
	addsd	%xmm1,%xmm13
	/* monotonicity check */
	movapd	%xmm12,%xmm3
	subsd	%xmm2,%xmm3
	movapd	%xmm2,%xmm4
	subsd	%xmm13,%xmm4
	mulsd	%xmm4,%xmm3
	xorpd	%xmm5,%xmm5
	cmplesd	%xmm5,%xmm3
	movapd	%xmm3,%xmm6
	andpd	%xmm2,%xmm6
	movapd	%xmm3,%xmm7
	andnpd	%xmm13,%xmm7
	andnpd	%xmm12,%xmm3
	orpd	%xmm6,%xmm3
	orpd	%xmm6,%xmm7
	test	%edx,%edx
	jnz	1f
	movsd	%xmm3,(%rsi,%rax)
	jmp	2f
1:
	movsd	%xmm7,(%rsi,%rax)
2:
	add	$8,%rax
	cmp	$56,%rax
	jne	.Lrv
	ret

	.size spark_faceflux,.-spark_faceflux

	.section .rodata
	.p2align 3
ABSM:	.quad 0x7fffffffffffffff
ONE:	.double 1.0
HALF:	.double 0.5
C13:	.double 0.33333333333333331
C16:	.double 0.16666666666666666
C56:	.double 0.83333333333333337
C76:	.double 1.1666666666666667
C116:	.double 1.8333333333333333
C1312:	.double 1.0833333333333333
C025:	.double 0.25
C3:	.double 3.0
C4:	.double 4.0
EPS:	.double 1e-36
ETA:	.double 1e-99
C085:	.double 0.85
C075:	.double 0.75
G01:	.double 0.1
G06:	.double 0.6
G03:	.double 0.3

	.section .note.GNU-stack,"",@progbits
