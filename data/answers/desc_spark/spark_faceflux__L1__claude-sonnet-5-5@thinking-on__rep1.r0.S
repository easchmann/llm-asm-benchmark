	.text
	.globl	spark_faceflux
	.type	spark_faceflux,@function

.macro T1 a,b,c,d,t
	movapd	\b,\t
	addsd	\t,\t
	movapd	\a,\d
	subsd	\t,\d
	addsd	\c,\d
.endm

.macro SQ d,k
	mulsd	\d,\d
	mulsd	\k,\d
.endm

.macro CK b,tau,t
	addsd	.Lc1e36(%rip),\b
	movapd	\tau,\t
	divsd	\b,\t
	addsd	.Lone(%rip),\t
	movapd	\t,\b
.endm

.macro WEIGHTS d1,d2,d3
	movapd	%xmm5,%xmm8
	mulsd	\d1,%xmm8
	movapd	%xmm6,%xmm9
	mulsd	\d2,%xmm9
	movapd	%xmm7,%xmm10
	mulsd	\d3,%xmm10
	movapd	%xmm8,%xmm11
	addsd	%xmm9,%xmm11
	addsd	%xmm10,%xmm11
	divsd	%xmm11,%xmm8
	divsd	%xmm11,%xmm9
	divsd	%xmm11,%xmm10
.endm

.macro STATE B,cs,U,F
	movsd	\B+0(%rsp),%xmm0
	movsd	\B+8(%rsp),%xmm1
	movsd	\B+16(%rsp),%xmm2
	movsd	\B+24(%rsp),%xmm3
	movsd	\B+32(%rsp),%xmm4
	movsd	\B+40(%rsp),%xmm5
	movsd	\B+48(%rsp),%xmm6
	movapd	%xmm5,%xmm7
	mulsd	%xmm4,%xmm7
	divsd	%xmm0,%xmm7
	sqrtsd	%xmm7,%xmm7
	movsd	%xmm7,\cs(%rsp)
	movapd	%xmm1,%xmm7
	mulsd	%xmm1,%xmm7
	movapd	%xmm2,%xmm8
	mulsd	%xmm2,%xmm8
	addsd	%xmm8,%xmm7
	movapd	%xmm3,%xmm8
	mulsd	%xmm3,%xmm8
	addsd	%xmm8,%xmm7
	movsd	.Lhalf(%rip),%xmm8
	mulsd	%xmm0,%xmm8
	mulsd	%xmm8,%xmm7
	addsd	%xmm6,%xmm7
	movsd	%xmm7,\U+32(%rsp)
	movsd	%xmm0,\U+0(%rsp)
	movapd	%xmm0,%xmm8
	mulsd	%xmm1,%xmm8
	movsd	%xmm8,\U+8(%rsp)
	movsd	%xmm8,\F+0(%rsp)
	movapd	%xmm0,%xmm9
	mulsd	%xmm2,%xmm9
	movsd	%xmm9,\U+16(%rsp)
	movapd	%xmm0,%xmm10
	mulsd	%xmm3,%xmm10
	movsd	%xmm10,\U+24(%rsp)
	movapd	%xmm8,%xmm11
	mulsd	%xmm1,%xmm11
	addsd	%xmm4,%xmm11
	movsd	%xmm11,\F+8(%rsp)
	movapd	%xmm8,%xmm11
	mulsd	%xmm2,%xmm11
	movsd	%xmm11,\F+16(%rsp)
	movapd	%xmm8,%xmm11
	mulsd	%xmm3,%xmm11
	movsd	%xmm11,\F+24(%rsp)
	movapd	%xmm7,%xmm11
	addsd	%xmm4,%xmm11
	mulsd	%xmm1,%xmm11
	movsd	%xmm11,\F+32(%rsp)
.endm

.macro COPYF off
	xor	%eax,%eax
1:	movsd	\off(%rsp,%rax),%xmm0
	movsd	%xmm0,424(%rsp,%rax)
	add	$8,%rax
	cmp	$40,%rax
	jne	1b
.endm

.macro CVEC off,d0,d1,d2,d3,d4
	movsd	\off+0(%r9),\d0
	movsd	\off+8(%r9),\d1
	movsd	\off+16(%r9),\d2
	movsd	\off+24(%r9),\d3
	movsd	\off+48(%r9),\d4
	movapd	\d1,%xmm11
	mulsd	\d1,%xmm11
	movapd	\d2,%xmm12
	mulsd	\d2,%xmm12
	addsd	%xmm12,%xmm11
	movapd	\d3,%xmm12
	mulsd	\d3,%xmm12
	addsd	%xmm12,%xmm11
	movsd	.Lhalf(%rip),%xmm12
	mulsd	\d0,%xmm12
	mulsd	%xmm12,%xmm11
	addsd	%xmm11,\d4
	mulsd	\d0,\d1
	mulsd	\d0,\d2
	mulsd	\d0,\d3
.endm

spark_faceflux:
	sub	$496,%rsp
	movsd	%xmm0,168(%rsp)
	movsd	%xmm1,176(%rsp)
	movsd	%xmm2,184(%rsp)
	movsd	%xmm3,192(%rsp)
	movsd	.Lc085(%rip),%xmm0
	subsd	.Lc075(%rip),%xmm0
	movsd	%xmm0,208(%rsp)
	lea	168(%rsi),%r9
	mov	$-1,%r10
.Lloop:
	/* flattening */
	movsd	.Lone(%rip),%xmm8
	lea	-56(%r9),%r11
	mov	$3,%eax
1:
	movsd	88(%r11),%xmm0
	subsd	-24(%r11),%xmm0
	andpd	.Labsmask(%rip),%xmm0
	movsd	144(%r11),%xmm1
	subsd	-80(%r11),%xmm1
	andpd	.Labsmask(%rip),%xmm1
	maxsd	.Lc1e99(%rip),%xmm1
	movapd	%xmm0,%xmm2
	divsd	%xmm1,%xmm2
	movsd	40(%r11),%xmm3
	mulsd	32(%r11),%xmm3
	movapd	%xmm0,%xmm4
	divsd	%xmm3,%xmm4
	movsd	.Lc085(%rip),%xmm5
	subsd	%xmm2,%xmm5
	divsd	208(%rsp),%xmm5
	minsd	.Lone(%rip),%xmm5
	xorpd	%xmm6,%xmm6
	maxsd	%xmm6,%xmm5
	movsd	64(%r11),%xmm6
	ucomisd	-48(%r11),%xmm6
	jae	2f
	movsd	.Lc075(%rip),%xmm7
	subsd	%xmm4,%xmm7
	divsd	.Lhalf(%rip),%xmm7
	minsd	.Lone(%rip),%xmm7
	maxsd	%xmm7,%xmm5
	jmp	3f
2:	movsd	.Lone(%rip),%xmm5
3:	minsd	%xmm5,%xmm8
	add	$56,%r11
	dec	%eax
	jnz	1b
	movapd	%xmm8,%xmm15
	movsd	.Lone(%rip),%xmm14
	subsd	%xmm15,%xmm14

	/* WENO */
	xor	%eax,%eax
.Lkloop:
	movsd	-112(%r9,%rax),%xmm0
	movsd	-56(%r9,%rax),%xmm1
	movsd	(%r9,%rax),%xmm2
	movsd	56(%r9,%rax),%xmm3
	movsd	112(%r9,%rax),%xmm4
	/* b1 */
	T1	%xmm0,%xmm1,%xmm2,%xmm5,%xmm8
	SQ	%xmm5,.Lc1312(%rip)
	movapd	%xmm1,%xmm8
	mulsd	.Lc4(%rip),%xmm8
	movapd	%xmm0,%xmm9
	subsd	%xmm8,%xmm9
	movapd	%xmm2,%xmm8
	mulsd	.Lc3(%rip),%xmm8
	addsd	%xmm8,%xmm9
	SQ	%xmm9,.Lcq(%rip)
	addsd	%xmm9,%xmm5
	/* b2 */
	T1	%xmm1,%xmm2,%xmm3,%xmm6,%xmm8
	SQ	%xmm6,.Lc1312(%rip)
	movapd	%xmm1,%xmm9
	subsd	%xmm3,%xmm9
	SQ	%xmm9,.Lcq(%rip)
	addsd	%xmm9,%xmm6
	/* b3 */
	T1	%xmm2,%xmm3,%xmm4,%xmm7,%xmm8
	SQ	%xmm7,.Lc1312(%rip)
	movapd	%xmm2,%xmm8
	mulsd	.Lc3(%rip),%xmm8
	movapd	%xmm3,%xmm9
	mulsd	.Lc4(%rip),%xmm9
	subsd	%xmm9,%xmm8
	addsd	%xmm4,%xmm8
	SQ	%xmm8,.Lcq(%rip)
	addsd	%xmm8,%xmm7
	/* tau */
	movapd	%xmm5,%xmm9
	subsd	%xmm7,%xmm9
	andpd	.Labsmask(%rip),%xmm9
	CK	%xmm5,%xmm9,%xmm10
	CK	%xmm6,%xmm9,%xmm10
	CK	%xmm7,%xmm9,%xmm10
	/* right */
	WEIGHTS	.Ld01(%rip),.Ld06(%rip),.Ld03(%rip)
	movapd	%xmm0,%xmm11
	addsd	%xmm11,%xmm11
	movapd	%xmm1,%xmm12
	mulsd	.Lc7(%rip),%xmm12
	subsd	%xmm12,%xmm11
	movapd	%xmm2,%xmm12
	mulsd	.Lc11(%rip),%xmm12
	addsd	%xmm12,%xmm11
	mulsd	%xmm8,%xmm11
	divsd	.Lc6(%rip),%xmm11
	movapd	%xmm2,%xmm12
	mulsd	.Lc5(%rip),%xmm12
	subsd	%xmm1,%xmm12
	movapd	%xmm3,%xmm13
	addsd	%xmm13,%xmm13
	addsd	%xmm13,%xmm12
	mulsd	%xmm9,%xmm12
	divsd	.Lc6(%rip),%xmm12
	addsd	%xmm12,%xmm11
	movapd	%xmm2,%xmm12
	addsd	%xmm12,%xmm12
	movapd	%xmm3,%xmm13
	mulsd	.Lc5(%rip),%xmm13
	addsd	%xmm13,%xmm12
	subsd	%xmm4,%xmm12
	mulsd	%xmm10,%xmm12
	divsd	.Lc6(%rip),%xmm12
	addsd	%xmm12,%xmm11
	movsd	%xmm11,200(%rsp)
	/* left */
	WEIGHTS	.Ld03(%rip),.Ld06(%rip),.Ld01(%rip)
	movapd	%xmm1,%xmm11
	mulsd	.Lc5(%rip),%xmm11
	subsd	%xmm0,%xmm11
	movapd	%xmm2,%xmm12
	addsd	%xmm12,%xmm12
	addsd	%xmm12,%xmm11
	mulsd	%xmm8,%xmm11
	divsd	.Lc6(%rip),%xmm11
	movapd	%xmm1,%xmm12
	addsd	%xmm12,%xmm12
	movapd	%xmm2,%xmm13
	mulsd	.Lc5(%rip),%xmm13
	addsd	%xmm13,%xmm12
	subsd	%xmm3,%xmm12
	mulsd	%xmm9,%xmm12
	divsd	.Lc6(%rip),%xmm12
	addsd	%xmm12,%xmm11
	movapd	%xmm2,%xmm12
	mulsd	.Lc11(%rip),%xmm12
	movapd	%xmm3,%xmm13
	mulsd	.Lc7(%rip),%xmm13
	subsd	%xmm13,%xmm12
	movapd	%xmm4,%xmm13
	addsd	%xmm13,%xmm13
	addsd	%xmm13,%xmm12
	mulsd	%xmm10,%xmm12
	divsd	.Lc6(%rip),%xmm12
	addsd	%xmm12,%xmm11
	/* blend */
	movsd	200(%rsp),%xmm12
	mulsd	%xmm15,%xmm12
	movapd	%xmm14,%xmm13
	mulsd	%xmm2,%xmm13
	addsd	%xmm13,%xmm12
	mulsd	%xmm15,%xmm11
	movapd	%xmm14,%xmm13
	mulsd	%xmm2,%xmm13
	addsd	%xmm13,%xmm11
	/* limiter */
	movapd	%xmm12,%xmm13
	subsd	%xmm2,%xmm13
	movapd	%xmm2,%xmm9
	subsd	%xmm11,%xmm9
	mulsd	%xmm9,%xmm13
	xorpd	%xmm10,%xmm10
	ucomisd	%xmm10,%xmm13
	ja	4f
	movapd	%xmm2,%xmm12
	movapd	%xmm2,%xmm11
4:	movsd	%xmm12,112(%rsp,%rax)
	movsd	%xmm11,56(%rsp,%rax)
	add	$8,%rax
	cmp	$56,%rax
	jne	.Lkloop
	/* clamp */
	movsd	56(%rsp),%xmm0
	maxsd	176(%rsp),%xmm0
	movsd	%xmm0,56(%rsp)
	movsd	88(%rsp),%xmm0
	maxsd	184(%rsp),%xmm0
	movsd	%xmm0,88(%rsp)
	movsd	112(%rsp),%xmm0
	maxsd	176(%rsp),%xmm0
	movsd	%xmm0,112(%rsp)
	movsd	144(%rsp),%xmm0
	maxsd	184(%rsp),%xmm0
	movsd	%xmm0,144(%rsp)

	test	%r10,%r10
	js	.Lskipface

	/* Riemann */
	movsd	168(%rsp),%xmm0
	ucomisd	0(%rsp),%xmm0
	ja	.Lzero
	ucomisd	32(%rsp),%xmm0
	ja	.Lzero
	ucomisd	56(%rsp),%xmm0
	ja	.Lzero
	ucomisd	88(%rsp),%xmm0
	ja	.Lzero
	STATE	0,216,264,304
	STATE	56,224,344,384
	movsd	8(%rsp),%xmm0
	subsd	216(%rsp),%xmm0
	movsd	64(%rsp),%xmm1
	subsd	224(%rsp),%xmm1
	minsd	%xmm1,%xmm0
	movsd	%xmm0,248(%rsp)
	movsd	8(%rsp),%xmm0
	addsd	216(%rsp),%xmm0
	movsd	64(%rsp),%xmm1
	addsd	224(%rsp),%xmm1
	maxsd	%xmm1,%xmm0
	movsd	%xmm0,256(%rsp)
	test	%rcx,%rcx
	jz	.Lnonhyb
	mov	(%rdx,%r10,8),%rax
	or	8(%rdx,%r10,8),%rax
	jz	.Lnonhyb
	xorpd	%xmm1,%xmm1
	movsd	248(%rsp),%xmm0
	ucomisd	%xmm1,%xmm0
	ja	.LhFL
	movsd	256(%rsp),%xmm2
	ucomisd	%xmm2,%xmm1
	ja	.LhFR
	xor	%eax,%eax
	movsd	256(%rsp),%xmm2
	movsd	248(%rsp),%xmm3
	movapd	%xmm2,%xmm4
	mulsd	%xmm3,%xmm4
	movapd	%xmm2,%xmm5
	subsd	%xmm3,%xmm5
5:	movsd	304(%rsp,%rax),%xmm6
	mulsd	%xmm2,%xmm6
	movsd	384(%rsp,%rax),%xmm7
	mulsd	%xmm3,%xmm7
	subsd	%xmm7,%xmm6
	movsd	344(%rsp,%rax),%xmm7
	subsd	264(%rsp,%rax),%xmm7
	mulsd	%xmm4,%xmm7
	addsd	%xmm7,%xmm6
	divsd	%xmm5,%xmm6
	movsd	%xmm6,424(%rsp,%rax)
	add	$8,%rax
	cmp	$40,%rax
	jne	5b
	jmp	.Lvisc
.LhFL:
	COPYF	304
	jmp	.Lvisc
.LhFR:
	COPYF	384
	jmp	.Lvisc
.Lnonhyb:
	movsd	248(%rsp),%xmm0
	movsd	256(%rsp),%xmm1
	xorpd	%xmm7,%xmm7
	ucomisd	%xmm7,%xmm0
	jae	.LhFL
	movsd	8(%rsp),%xmm2
	movsd	64(%rsp),%xmm3
	movapd	%xmm1,%xmm4
	subsd	%xmm3,%xmm4
	movapd	%xmm0,%xmm5
	subsd	%xmm2,%xmm5
	movsd	56(%rsp),%xmm6
	mulsd	%xmm3,%xmm6
	mulsd	%xmm4,%xmm6
	movsd	0(%rsp),%xmm7
	mulsd	%xmm2,%xmm7
	mulsd	%xmm5,%xmm7
	subsd	%xmm7,%xmm6
	addsd	32(%rsp),%xmm6
	subsd	88(%rsp),%xmm6
	movsd	56(%rsp),%xmm8
	mulsd	%xmm4,%xmm8
	movsd	0(%rsp),%xmm9
	mulsd	%xmm5,%xmm9
	subsd	%xmm9,%xmm8
	divsd	%xmm8,%xmm6
	movapd	%xmm6,%xmm10
	subsd	%xmm2,%xmm10
	mulsd	%xmm10,%xmm9
	addsd	32(%rsp),%xmm9
	movsd	%xmm6,464(%rsp)
	movsd	%xmm9,472(%rsp)
	xorpd	%xmm7,%xmm7
	ucomisd	%xmm7,%xmm6
	jae	.LchL
	movsd	256(%rsp),%xmm0
	ucomisd	%xmm7,%xmm0
	jae	.LchR
	COPYF	384
	jmp	.Lvisc
.LchL:
	movsd	248(%rsp),%xmm0
	mov	%rsp,%r11
	mov	%rsp,%rax
	jmp	.Lcalc
.LchR:
	movsd	256(%rsp),%xmm0
	lea	56(%rsp),%r11
	lea	80(%rsp),%rax
.Lcalc:
	movapd	%xmm0,%xmm1
	subsd	%xmm6,%xmm1
	movapd	%xmm0,%xmm2
	subsd	8(%r11),%xmm2
	movsd	(%r11),%xmm3
	mulsd	%xmm2,%xmm3
	divsd	%xmm1,%xmm3
	movapd	%xmm3,%xmm4
	subsd	264(%rax),%xmm4
	mulsd	%xmm0,%xmm4
	addsd	304(%rax),%xmm4
	movsd	%xmm4,424(%rsp)
	movapd	%xmm3,%xmm4
	mulsd	%xmm6,%xmm4
	subsd	272(%rax),%xmm4
	mulsd	%xmm0,%xmm4
	addsd	312(%rax),%xmm4
	movsd	%xmm4,432(%rsp)
	movsd	(%r11),%xmm4
	mulsd	16(%r11),%xmm4
	mulsd	%xmm2,%xmm4
	divsd	%xmm1,%xmm4
	subsd	280(%rax),%xmm4
	mulsd	%xmm0,%xmm4
	addsd	320(%rax),%xmm4
	movsd	%xmm4,440(%rsp)
	movsd	(%r11),%xmm4
	mulsd	24(%r11),%xmm4
	mulsd	%xmm2,%xmm4
	divsd	%xmm1,%xmm4
	subsd	288(%rax),%xmm4
	mulsd	%xmm0,%xmm4
	addsd	328(%rax),%xmm4
	movsd	%xmm4,448(%rsp)
	movsd	296(%rax),%xmm4
	mulsd	%xmm2,%xmm4
	divsd	%xmm1,%xmm4
	movsd	472(%rsp),%xmm5
	mulsd	%xmm6,%xmm5
	movsd	32(%r11),%xmm7
	mulsd	8(%r11),%xmm7
	subsd	%xmm7,%xmm5
	divsd	%xmm1,%xmm5
	addsd	%xmm5,%xmm4
	subsd	296(%rax),%xmm4
	mulsd	%xmm0,%xmm4
	addsd	336(%rax),%xmm4
	movsd	%xmm4,456(%rsp)
	jmp	.Lvisc
.Lzero:
	xorpd	%xmm0,%xmm0
	movsd	%xmm0,424(%rsp)
	movsd	%xmm0,432(%rsp)
	movsd	%xmm0,440(%rsp)
	movsd	%xmm0,448(%rsp)
	movsd	%xmm0,456(%rsp)
.Lvisc:
	movsd	-48(%r9),%xmm0
	subsd	8(%r9),%xmm0
	xorpd	%xmm1,%xmm1
	maxsd	%xmm1,%xmm0
	mulsd	192(%rsp),%xmm0
	CVEC	-56,%xmm1,%xmm2,%xmm3,%xmm4,%xmm5
	CVEC	0,%xmm6,%xmm7,%xmm8,%xmm9,%xmm10
	movapd	%xmm1,%xmm11
	subsd	%xmm6,%xmm11
	mulsd	%xmm0,%xmm11
	addsd	424(%rsp),%xmm11
	movsd	%xmm11,0(%r8)
	movapd	%xmm2,%xmm11
	subsd	%xmm7,%xmm11
	mulsd	%xmm0,%xmm11
	addsd	432(%rsp),%xmm11
	movsd	%xmm11,8(%r8)
	movapd	%xmm3,%xmm11
	subsd	%xmm8,%xmm11
	mulsd	%xmm0,%xmm11
	addsd	440(%rsp),%xmm11
	movsd	%xmm11,16(%r8)
	movapd	%xmm4,%xmm11
	subsd	%xmm9,%xmm11
	mulsd	%xmm0,%xmm11
	addsd	448(%rsp),%xmm11
	movsd	%xmm11,24(%r8)
	movapd	%xmm5,%xmm11
	subsd	%xmm10,%xmm11
	mulsd	%xmm0,%xmm11
	addsd	456(%rsp),%xmm11
	movsd	%xmm11,32(%r8)
	add	$40,%r8
.Lskipface:
	movups	112(%rsp),%xmm0
	movups	%xmm0,0(%rsp)
	movups	128(%rsp),%xmm0
	movups	%xmm0,16(%rsp)
	movups	144(%rsp),%xmm0
	movups	%xmm0,32(%rsp)
	movsd	160(%rsp),%xmm0
	movsd	%xmm0,48(%rsp)
	add	$56,%r9
	inc	%r10
	cmp	%rdi,%r10
	jle	.Lloop
	add	$496,%rsp
	ret
	.size	spark_faceflux,.-spark_faceflux

	.section .rodata
	.balign 16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.balign 8
.Lone:	.double	1.0
.Lhalf:	.double	0.5
.Lc1e99:	.double	1e-99
.Lc1e36:	.double	1e-36
.Lc085:	.double	0.85
.Lc075:	.double	0.75
.Lc1312:	.double	1.0833333333333333
.Lcq:	.double	0.25
.Lc3:	.double	3.0
.Lc4:	.double	4.0
.Lc5:	.double	5.0
.Lc6:	.double	6.0
.Lc7:	.double	7.0
.Lc11:	.double	11.0
.Ld01:	.double	0.1
.Ld06:	.double	0.6
.Ld03:	.double	0.3
	.section .note.GNU-stack,"",@progbits
