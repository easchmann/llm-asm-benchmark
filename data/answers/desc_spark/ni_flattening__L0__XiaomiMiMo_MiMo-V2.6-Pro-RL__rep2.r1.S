	.file	"ni_flattening.S"

	.text
	.p2align 4
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	/* System V AMD64: rdi = n, rsi = q, rdx = flat */
	testq	%rdi, %rdi
	jle	.Ldone

	/* constants (caller-saved XMM8..XMM15 are safe to use) */
	movsd	.Labs(%rip), %xmm8	/* 0x7fffffffffffffff, abs mask   */
	movsd	.Lone(%rip), %xmm9	/* 1.0                            */
	xorpd	%xmm10, %xmm10		/* 0.0                            */
	movsd	.Leps(%rip), %xmm11	/* 1e-99                          */
	movsd	.L085(%rip), %xmm12	/* 0.85                           */
	movsd	.L010(%rip), %xmm13	/* 0.10                           */
	movsd	.L075(%rip), %xmm14	/* 0.75                           */
	movsd	.Lhalf(%rip), %xmm15	/* 0.5                            */

	movq	%rsi, %r9		/* r9 = q + 56*i                  */
	movq	%rdx, %r8		/* r8 = flat + i                  */

	.p2align 4
.Lloop:
	/* dp = fabs( Q(i+1,PRES) - Q(i-1,PRES) ) */
	movsd	200(%r9), %xmm0		/* Q(i+1, PRES)  */
	movsd	88(%r9), %xmm1		/* Q(i-1, PRES)  */
	subsd	%xmm1, %xmm0
	andpd	%xmm8, %xmm0		/* |dp|          */

	/* den = max( fabs( Q(i+2,PRES) - Q(i-2,PRES) ), 1e-99 ) */
	movsd	256(%r9), %xmm1		/* Q(i+2, PRES)  */
	subsd	32(%r9), %xmm1		/* Q(i-2, PRES)  */
	andpd	%xmm8, %xmm1		/* |dp2|         */
	maxsd	%xmm11, %xmm1		/* den           */

	/* b = |dp| / den */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	/* a = clamp( (0.85 - b) / 0.10 , 0 , 1 ) */
	movapd	%xmm12, %xmm3		/* 0.85          */
	subsd	%xmm2, %xmm3		/* 0.85 - b      */
	divsd	%xmm13, %xmm3		/* / 0.10        */
	minsd	%xmm9, %xmm3		/* < 1.0 ? ...   */
	maxsd	%xmm10, %xmm3		/* > 0.0 ? ...   */

	/* z = |dp| / ( Q(i,GAMC) * Q(i,PRES) ) */
	movsd	152(%r9), %xmm4		/* Q(i, GAMC)    */
	mulsd	144(%r9), %xmm4		/* Q(i, PRES)    */
	movapd	%xmm0, %xmm5		/* |dp|          */
	divsd	%xmm4, %xmm5		/* z             */

	/* fz = min( (0.75 - z) / 0.50 , 1.0 )   (no lower clamp, as in C) */
	movapd	%xmm14, %xmm4		/* 0.75          */
	subsd	%xmm5, %xmm4		/* 0.75 - z      */
	divsd	%xmm15, %xmm4		/* / 0.50        */
	minsd	%xmm9, %xmm4		/* fz <= 1.0     */

	/* if ( Q(i+1,VELX) < Q(i,VELX) ) f = max(a,fz)  else  f = 1.0 */
	movsd	176(%r9), %xmm6		/* Q(i+1, VELX)  */
	movsd	120(%r9), %xmm7		/* Q(i,   VELX)  */
	ucomisd	%xmm7, %xmm6		/* xmm6 ? xmm7   */
	jp	.Lnofast		/* unordered -> condition false */
	jae	.Lnofast		/* vel(i+1) >= vel(i) -> f = 1.0 */

	maxsd	%xmm4, %xmm3		/* f = max(a, fz) */
	movapd	%xmm3, %xmm5
	jmp	.Lclamp

	.p2align 4
.Lnofast:
	movapd	%xmm9, %xmm5		/* f = 1.0        */

.Lclamp:
	/* flat[i] = f < 1.0 ? f : 1.0 */
	minsd	%xmm9, %xmm5
	movsd	%xmm5, (%r8)

	addq	$56, %r9
	addq	$8, %r8
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align 3
.Labs:
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0
.Leps:
	.double	1e-99
.L085:
	.quad	0x3FEB333333333333	/* 0.85, correctly rounded */
.L010:
	.quad	0x3FB999999999999A	/* 0.10, correctly rounded */
.L075:
	.double	0.75
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
