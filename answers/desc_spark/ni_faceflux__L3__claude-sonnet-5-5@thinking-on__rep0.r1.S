	.section .rodata
	.balign 16
ABSMASK:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
C2:	.double 2.0
C3:	.double 3.0
C4:	.double 4.0
C5:	.double 5.0
C6:	.double 6.0
C7:	.double 7.0
C11:	.double 11.0
K1312:	.double 1.0833333333333333
QUARTER:	.double 0.25
HALF:	.double 0.5
ONE:	.double 1.0
EPS36:	.double 1e-36
B99:	.double 1e-99
W01:	.double 0.1
W03:	.double 0.3
W06:	.double 0.6
C085:	.double 0.85
C075:	.double 0.75
C010:	.double 0.10
C050:	.double 0.50

	.text
	.globl ni_faceflux
	.type ni_faceflux,@function

.macro COPY5 off
	movsd \off+0(%r15),%xmm0
	movsd %xmm0,0(%r14)
	movsd \off+8(%r15),%xmm0
	movsd %xmm0,8(%r14)
	movsd \off+16(%r15),%xmm0
	movsd %xmm0,16(%r14)
	movsd \off+24(%r15),%xmm0
	movsd %xmm0,24(%r14)
	movsd \off+32(%r15),%xmm0
	movsd %xmm0,32(%r14)
.endm

# st = state offset, uo = conserved offset, fo = physical flux offset, s = reg with S
# expects xmm6 = qs, xmm7 = ps
.macro STAR st, uo, fo, s
	movapd \s,%xmm9
	movapd %xmm9,%xmm10
	subsd \st+8(%r15),%xmm10
	movapd %xmm9,%xmm11
	subsd %xmm6,%xmm11
	movsd \st+0(%r15),%xmm12
	mulsd %xmm10,%xmm12
	divsd %xmm11,%xmm12
	movapd %xmm12,%xmm13
	subsd \uo+0(%r15),%xmm13
	mulsd %xmm9,%xmm13
	addsd \fo+0(%r15),%xmm13
	movsd %xmm13,0(%r14)
	movapd %xmm12,%xmm13
	mulsd %xmm6,%xmm13
	subsd \uo+8(%r15),%xmm13
	mulsd %xmm9,%xmm13
	addsd \fo+8(%r15),%xmm13
	movsd %xmm13,8(%r14)
	movapd %xmm12,%xmm13
	mulsd \st+16(%r15),%xmm13
	subsd \uo+16(%r15),%xmm13
	mulsd %xmm9,%xmm13
	addsd \fo+16(%r15),%xmm13
	movsd %xmm13,16(%r14)
	movapd %xmm12,%xmm13
	mulsd \st+24(%r15),%xmm13
	subsd \uo+24(%r15),%xmm13
	mulsd %xmm9,%xmm13
	addsd \fo+24(%r15),%xmm13
	movsd %xmm13,24(%r14)
	movsd \uo+32(%r15),%xmm13
	mulsd %xmm10,%xmm13
	movapd %xmm7,%xmm14
	mulsd %xmm6,%xmm14
	addsd %xmm14,%xmm13
	movsd \st+32(%r15),%xmm14
	mulsd \st+8(%r15),%xmm14
	subsd %xmm14,%xmm13
	divsd %xmm11,%xmm13
	subsd \uo+32(%r15),%xmm13
	mulsd %xmm9,%xmm13
	addsd \fo+32(%r15),%xmm13
	movsd %xmm13,32(%r14)
.endm

ni_faceflux:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	sub $648,%rsp
	mov %rsp,%r15
	movsd %xmm0,0(%r15)
	movsd %xmm1,8(%r15)
	movsd %xmm2,16(%r15)
	movsd %xmm3,24(%r15)
	mov %rcx,32(%r15)
	mov %rdi,40(%r15)
	mov %rsi,48(%r15)
	mov %rdx,56(%r15)
	mov %r8,64(%r15)
	mov %rsi,%rbx
	call cell_recon
	call copyR
	add $56,%rbx
	xor %r13d,%r13d
	mov %r8,%r14
.Lloop:
	call cell_recon
	movsd 200(%r15),%xmm0
	minsd 88(%r15),%xmm0
	minsd 232(%r15),%xmm0
	minsd 120(%r15),%xmm0
	movsd 0(%r15),%xmm1
	ucomisd %xmm0,%xmm1
	ja .Lzero
	lea 200(%r15),%r9
	lea 256(%r15),%r10
	lea 296(%r15),%r11
	call side
	movsd %xmm0,416(%r15)
	lea 88(%r15),%r9
	lea 336(%r15),%r10
	lea 376(%r15),%r11
	call side
	movsd %xmm0,424(%r15)
	movsd 208(%r15),%xmm2
	movapd %xmm2,%xmm3
	addsd 416(%r15),%xmm2
	subsd 416(%r15),%xmm3
	movsd 96(%r15),%xmm4
	movapd %xmm4,%xmm5
	addsd 424(%r15),%xmm4
	subsd 424(%r15),%xmm5
	minsd %xmm5,%xmm3
	maxsd %xmm4,%xmm2
	xorpd %xmm0,%xmm0
	cmpq $0,32(%r15)
	je .Lhllc
	mov 56(%r15),%rax
	mov (%rax,%r13,8),%rcx
	or 8(%rax,%r13,8),%rcx
	je .Lhllc
	ucomisd %xmm0,%xmm3
	ja .LcopyFL
	ucomisd %xmm2,%xmm0
	ja .LcopyFR
	movapd %xmm2,%xmm4
	mulsd %xmm3,%xmm4
	movapd %xmm2,%xmm5
	subsd %xmm3,%xmm5
	xor %r10d,%r10d
.Lhll_k:
	movsd 296(%r15,%r10,8),%xmm6
	mulsd %xmm2,%xmm6
	movsd 376(%r15,%r10,8),%xmm7
	mulsd %xmm3,%xmm7
	subsd %xmm7,%xmm6
	movsd 336(%r15,%r10,8),%xmm7
	subsd 256(%r15,%r10,8),%xmm7
	mulsd %xmm4,%xmm7
	addsd %xmm7,%xmm6
	divsd %xmm5,%xmm6
	movsd %xmm6,(%r14,%r10,8)
	inc %r10
	cmp $5,%r10
	jb .Lhll_k
	jmp .Ldone_flux
.Lhllc:
	ucomisd %xmm0,%xmm3
	jae .LcopyFL
	ucomisd %xmm2,%xmm0
	ja .LcopyFR
	movapd %xmm3,%xmm4
	subsd 208(%r15),%xmm4
	mulsd 200(%r15),%xmm4
	movapd %xmm2,%xmm5
	subsd 96(%r15),%xmm5
	mulsd 88(%r15),%xmm5
	movapd %xmm5,%xmm6
	mulsd 96(%r15),%xmm6
	movapd %xmm4,%xmm7
	mulsd 208(%r15),%xmm7
	subsd %xmm7,%xmm6
	addsd 232(%r15),%xmm6
	subsd 120(%r15),%xmm6
	movapd %xmm5,%xmm7
	subsd %xmm4,%xmm7
	divsd %xmm7,%xmm6
	movapd %xmm6,%xmm7
	subsd 208(%r15),%xmm7
	mulsd %xmm4,%xmm7
	addsd 232(%r15),%xmm7
	ucomisd %xmm0,%xmm6
	jae .Lleft
	STAR 88,336,376,%xmm2
	jmp .Ldone_flux
.Lleft:
	STAR 200,256,296,%xmm3
	jmp .Ldone_flux
.LcopyFL:
	COPY5 296
	jmp .Ldone_flux
.LcopyFR:
	COPY5 376
	jmp .Ldone_flux
.Lzero:
	xorpd %xmm0,%xmm0
	movsd %xmm0,0(%r14)
	movsd %xmm0,8(%r14)
	movsd %xmm0,16(%r14)
	movsd %xmm0,24(%r14)
	movsd %xmm0,32(%r14)
.Ldone_flux:
	movsd 24(%r15),%xmm0
	xorpd %xmm1,%xmm1
	ucomisd %xmm1,%xmm0
	jbe .Lnovisc
	movsd 64(%rbx),%xmm1
	subsd 120(%rbx),%xmm1
	xorpd %xmm2,%xmm2
	maxsd %xmm2,%xmm1
	mulsd %xmm0,%xmm1
	movsd %xmm1,608(%r15)
	lea 56(%rbx),%r9
	lea 448(%r15),%r10
	lea 488(%r15),%r11
	call side
	lea 112(%rbx),%r9
	lea 528(%r15),%r10
	lea 568(%r15),%r11
	call side
	xor %r10d,%r10d
.Lvk:
	movsd 448(%r15,%r10,8),%xmm0
	subsd 528(%r15,%r10,8),%xmm0
	mulsd 608(%r15),%xmm0
	addsd (%r14,%r10,8),%xmm0
	movsd %xmm0,(%r14,%r10,8)
	inc %r10
	cmp $5,%r10
	jb .Lvk
.Lnovisc:
	call copyR
	add $56,%rbx
	add $40,%r14
	inc %r13
	cmp 40(%r15),%r13
	jbe .Lloop
	add $648,%rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

copyR:
	movsd 144(%r15),%xmm0
	movsd %xmm0,200(%r15)
	movsd 152(%r15),%xmm0
	movsd %xmm0,208(%r15)
	movsd 160(%r15),%xmm0
	movsd %xmm0,216(%r15)
	movsd 168(%r15),%xmm0
	movsd %xmm0,224(%r15)
	movsd 176(%r15),%xmm0
	movsd %xmm0,232(%r15)
	movsd 184(%r15),%xmm0
	movsd %xmm0,240(%r15)
	movsd 192(%r15),%xmm0
	movsd %xmm0,248(%r15)
	ret

# r9 = state ptr, r10 = U out (5), r11 = F out (5); returns sound speed in xmm0
side:
	movsd (%r9),%xmm0
	movsd 8(%r9),%xmm1
	movsd 16(%r9),%xmm2
	movsd 24(%r9),%xmm3
	movsd 32(%r9),%xmm4
	movsd 40(%r9),%xmm5
	movsd 48(%r9),%xmm6
	movapd %xmm0,%xmm7
	mulsd %xmm1,%xmm7
	movapd %xmm0,%xmm8
	mulsd %xmm2,%xmm8
	movapd %xmm0,%xmm9
	mulsd %xmm3,%xmm9
	movapd %xmm1,%xmm10
	mulsd %xmm1,%xmm10
	movapd %xmm2,%xmm11
	mulsd %xmm2,%xmm11
	addsd %xmm11,%xmm10
	movapd %xmm3,%xmm11
	mulsd %xmm3,%xmm11
	addsd %xmm11,%xmm10
	movsd HALF(%rip),%xmm11
	mulsd %xmm0,%xmm11
	mulsd %xmm10,%xmm11
	addsd %xmm6,%xmm11
	movsd %xmm0,(%r10)
	movsd %xmm7,8(%r10)
	movsd %xmm8,16(%r10)
	movsd %xmm9,24(%r10)
	movsd %xmm11,32(%r10)
	movapd %xmm0,%xmm12
	mulsd %xmm1,%xmm12
	movsd %xmm12,(%r11)
	mulsd %xmm1,%xmm7
	addsd %xmm4,%xmm7
	movsd %xmm7,8(%r11)
	mulsd %xmm1,%xmm8
	movsd %xmm8,16(%r11)
	mulsd %xmm1,%xmm9
	movsd %xmm9,24(%r11)
	addsd %xmm4,%xmm11
	mulsd %xmm1,%xmm11
	movsd %xmm11,32(%r11)
	mulsd %xmm4,%xmm5
	divsd %xmm0,%xmm5
	sqrtsd %xmm5,%xmm0
	ret

# rbx = pointer to cell c-2 ; fills Lbuf (88) and Rbuf (144)
cell_recon:
	movsd 200(%rbx),%xmm0
	subsd 88(%rbx),%xmm0
	andpd ABSMASK(%rip),%xmm0
	movsd 256(%rbx),%xmm1
	subsd 32(%rbx),%xmm1
	andpd ABSMASK(%rip),%xmm1
	maxsd B99(%rip),%xmm1
	movapd %xmm0,%xmm2
	divsd %xmm1,%xmm2
	movsd 152(%rbx),%xmm3
	mulsd 144(%rbx),%xmm3
	movapd %xmm0,%xmm4
	divsd %xmm3,%xmm4
	movsd ONE(%rip),%xmm15
	movsd 176(%rbx),%xmm5
	ucomisd 120(%rbx),%xmm5
	jae .Lnoflat
	movsd C085(%rip),%xmm5
	subsd %xmm2,%xmm5
	divsd C010(%rip),%xmm5
	xorpd %xmm7,%xmm7
	maxsd %xmm7,%xmm5
	minsd ONE(%rip),%xmm5
	movsd C075(%rip),%xmm6
	subsd %xmm4,%xmm6
	divsd C050(%rip),%xmm6
	minsd ONE(%rip),%xmm6
	maxsd %xmm6,%xmm5
	minsd ONE(%rip),%xmm5
	movapd %xmm5,%xmm15
.Lnoflat:
	xor %r10d,%r10d
.Lrv:
	movsd (%rbx,%r10,8),%xmm0
	movsd 56(%rbx,%r10,8),%xmm1
	movsd 112(%rbx,%r10,8),%xmm2
	movsd 168(%rbx,%r10,8),%xmm3
	movsd 224(%rbx,%r10,8),%xmm4
	call recon_var
	movsd %xmm8,144(%r15,%r10,8)
	movsd %xmm14,88(%r15,%r10,8)
	inc %r10
	cmp $7,%r10
	jb .Lrv
	movsd 88(%r15),%xmm0
	maxsd 8(%r15),%xmm0
	movsd %xmm0,88(%r15)
	movsd 120(%r15),%xmm0
	maxsd 16(%r15),%xmm0
	movsd %xmm0,120(%r15)
	movsd 144(%r15),%xmm0
	maxsd 8(%r15),%xmm0
	movsd %xmm0,144(%r15)
	movsd 176(%r15),%xmm0
	maxsd 16(%r15),%xmm0
	movsd %xmm0,176(%r15)
	ret

# in: xmm0..xmm4 = s0..s4, xmm15 = coef ; out: xmm8 = right, xmm14 = left
recon_var:
	# b1
	movapd %xmm1,%xmm5
	mulsd C2(%rip),%xmm5
	movapd %xmm0,%xmm6
	subsd %xmm5,%xmm6
	addsd %xmm2,%xmm6
	mulsd %xmm6,%xmm6
	mulsd K1312(%rip),%xmm6
	movapd %xmm1,%xmm7
	mulsd C4(%rip),%xmm7
	movapd %xmm0,%xmm8
	subsd %xmm7,%xmm8
	movapd %xmm2,%xmm7
	mulsd C3(%rip),%xmm7
	addsd %xmm7,%xmm8
	mulsd %xmm8,%xmm8
	mulsd QUARTER(%rip),%xmm8
	addsd %xmm8,%xmm6
	# b2
	movapd %xmm2,%xmm5
	mulsd C2(%rip),%xmm5
	movapd %xmm1,%xmm7
	subsd %xmm5,%xmm7
	addsd %xmm3,%xmm7
	mulsd %xmm7,%xmm7
	mulsd K1312(%rip),%xmm7
	movapd %xmm1,%xmm8
	subsd %xmm3,%xmm8
	mulsd %xmm8,%xmm8
	mulsd QUARTER(%rip),%xmm8
	addsd %xmm8,%xmm7
	# b3
	movapd %xmm3,%xmm5
	mulsd C2(%rip),%xmm5
	movapd %xmm2,%xmm8
	subsd %xmm5,%xmm8
	addsd %xmm4,%xmm8
	mulsd %xmm8,%xmm8
	mulsd K1312(%rip),%xmm8
	movapd %xmm2,%xmm9
	mulsd C3(%rip),%xmm9
	movapd %xmm3,%xmm5
	mulsd C4(%rip),%xmm5
	subsd %xmm5,%xmm9
	addsd %xmm4,%xmm9
	mulsd %xmm9,%xmm9
	mulsd QUARTER(%rip),%xmm9
	addsd %xmm9,%xmm8
	# tau
	movapd %xmm6,%xmm9
	subsd %xmm8,%xmm9
	andpd ABSMASK(%rip),%xmm9
	movapd %xmm9,%xmm10
	addsd EPS36(%rip),%xmm6
	divsd %xmm6,%xmm10
	addsd ONE(%rip),%xmm10
	movapd %xmm9,%xmm11
	addsd EPS36(%rip),%xmm7
	divsd %xmm7,%xmm11
	addsd ONE(%rip),%xmm11
	movapd %xmm9,%xmm12
	addsd EPS36(%rip),%xmm8
	divsd %xmm8,%xmm12
	addsd ONE(%rip),%xmm12
	# right weights
	movapd %xmm10,%xmm5
	mulsd W01(%rip),%xmm5
	movapd %xmm11,%xmm6
	mulsd W06(%rip),%xmm6
	movapd %xmm12,%xmm7
	mulsd W03(%rip),%xmm7
	movapd %xmm5,%xmm8
	addsd %xmm6,%xmm8
	addsd %xmm7,%xmm8
	divsd %xmm8,%xmm5
	divsd %xmm8,%xmm6
	divsd %xmm8,%xmm7
	movapd %xmm0,%xmm8
	mulsd C2(%rip),%xmm8
	movapd %xmm1,%xmm9
	mulsd C7(%rip),%xmm9
	subsd %xmm9,%xmm8
	movapd %xmm2,%xmm9
	mulsd C11(%rip),%xmm9
	addsd %xmm9,%xmm8
	divsd C6(%rip),%xmm8
	mulsd %xmm5,%xmm8
	movapd %xmm2,%xmm9
	mulsd C5(%rip),%xmm9
	subsd %xmm1,%xmm9
	movapd %xmm3,%xmm13
	mulsd C2(%rip),%xmm13
	addsd %xmm13,%xmm9
	divsd C6(%rip),%xmm9
	mulsd %xmm6,%xmm9
	addsd %xmm9,%xmm8
	movapd %xmm2,%xmm9
	mulsd C2(%rip),%xmm9
	movapd %xmm3,%xmm13
	mulsd C5(%rip),%xmm13
	addsd %xmm13,%xmm9
	subsd %xmm4,%xmm9
	divsd C6(%rip),%xmm9
	mulsd %xmm7,%xmm9
	addsd %xmm9,%xmm8
	# left weights
	movapd %xmm10,%xmm5
	mulsd W03(%rip),%xmm5
	movapd %xmm11,%xmm6
	mulsd W06(%rip),%xmm6
	movapd %xmm12,%xmm7
	mulsd W01(%rip),%xmm7
	movapd %xmm5,%xmm14
	addsd %xmm6,%xmm14
	addsd %xmm7,%xmm14
	divsd %xmm14,%xmm5
	divsd %xmm14,%xmm6
	divsd %xmm14,%xmm7
	movapd %xmm1,%xmm9
	mulsd C5(%rip),%xmm9
	subsd %xmm0,%xmm9
	movapd %xmm2,%xmm13
	mulsd C2(%rip),%xmm13
	addsd %xmm13,%xmm9
	divsd C6(%rip),%xmm9
	mulsd %xmm5,%xmm9
	movapd %xmm9,%xmm14
	movapd %xmm1,%xmm9
	mulsd C2(%rip),%xmm9
	movapd %xmm2,%xmm13
	mulsd C5(%rip),%xmm13
	addsd %xmm13,%xmm9
	subsd %xmm3,%xmm9
	divsd C6(%rip),%xmm9
	mulsd %xmm6,%xmm9
	addsd %xmm9,%xmm14
	movapd %xmm2,%xmm9
	mulsd C11(%rip),%xmm9
	movapd %xmm3,%xmm13
	mulsd C7(%rip),%xmm13
	subsd %xmm13,%xmm9
	movapd %xmm4,%xmm13
	mulsd C2(%rip),%xmm13
	addsd %xmm13,%xmm9
	divsd C6(%rip),%xmm9
	mulsd %xmm7,%xmm9
	addsd %xmm9,%xmm14
	# mix with cell value
	movsd ONE(%rip),%xmm13
	subsd %xmm15,%xmm13
	movapd %xmm2,%xmm9
	mulsd %xmm13,%xmm9
	mulsd %xmm15,%xmm8
	addsd %xmm9,%xmm8
	mulsd %xmm15,%xmm14
	addsd %xmm9,%xmm14
	# monotonicity
	movapd %xmm8,%xmm5
	subsd %xmm2,%xmm5
	movapd %xmm2,%xmm6
	subsd %xmm14,%xmm6
	mulsd %xmm6,%xmm5
	xorpd %xmm7,%xmm7
	ucomisd %xmm5,%xmm7
	jae .Lflat
	ret
.Lflat:
	movapd %xmm2,%xmm8
	movapd %xmm2,%xmm14
	ret

	.size ni_faceflux,.-ni_faceflux
	.section .note.GNU-stack,"",@progbits
