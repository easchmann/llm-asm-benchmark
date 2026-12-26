	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

# Frame layout (offsets from %rbp):
#   -48 tiny, -56 smalldens, -64 smallpres, -72 cvisc
#   -80 sum of both buffer addresses, -88 hybrid, -96 n
#   bufA -208 (14 doubles: right-face state 0..6, left-face state 7..13)
#   bufB -320
#   Ls -384, Rs -448 (rho,u,v,w,p,E,c)
#   FL -488, FR -528 (physical fluxes), UL -568, UR -608 (conserved vectors)

.macro TINYCHK addr
	vmovsd	\addr, %xmm0
	vucomisd %xmm2, %xmm0
	jbe	1f
	vucomisd %xmm1, %xmm0
	jb	.Lzeroflux
1:
.endm

.macro HLLK fl, fr, ul, ur, o
	vmulsd	\fl(%rbp), %xmm15, %xmm0
	vmulsd	\fr(%rbp), %xmm14, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	\ur(%rbp), %xmm1
	vsubsd	\ul(%rbp), %xmm1, %xmm1
	vmulsd	%xmm1, %xmm8, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm9, %xmm0, %xmm0
	vmovsd	%xmm0, \o(%r15)
.endm

.macro VISCK ul, ur, o
	vmovsd	\ul(%rbp), %xmm1
	vsubsd	\ur(%rbp), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	\o(%r15), %xmm1, %xmm1
	vmovsd	%xmm1, \o(%r15)
.endm

spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$568, %rsp
	vmovsd	%xmm0, -48(%rbp)
	vmovsd	%xmm1, -56(%rbp)
	vmovsd	%xmm2, -64(%rbp)
	vmovsd	%xmm3, -72(%rbp)
	mov	%rcx, -88(%rbp)
	mov	%rdi, -96(%rbp)
	mov	%rdx, %r14
	mov	%r8, %r15
	lea	224(%rsi), %r13
	lea	-208(%rbp), %rbx
	lea	-320(%rbp), %rax
	add	%rbx, %rax
	mov	%rax, -80(%rbp)
	lea	168(%rsi), %rdi
	mov	%rbx, %rsi
	call	.Lrecon
	xor	%r12d, %r12d

.Lloop:
	mov	-80(%rbp), %rsi
	sub	%rbx, %rsi
	mov	%r13, %rdi
	call	.Lrecon
	vmovsd	-48(%rbp), %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	mov	-80(%rbp), %rax
	sub	%rbx, %rax
	TINYCHK	(%rbx)
	TINYCHK	32(%rbx)
	TINYCHK	56(%rax)
	TINYCHK	88(%rax)
	mov	%rbx, %rdi
	lea	-384(%rbp), %rsi
	lea	-568(%rbp), %rdx
	lea	-488(%rbp), %rcx
	call	.Lprep
	mov	-80(%rbp), %rdi
	sub	%rbx, %rdi
	add	$56, %rdi
	lea	-448(%rbp), %rsi
	lea	-608(%rbp), %rdx
	lea	-528(%rbp), %rcx
	call	.Lprep
	vxorpd	%xmm13, %xmm13, %xmm13
	vmovsd	-376(%rbp), %xmm0
	vsubsd	-336(%rbp), %xmm0, %xmm1
	vaddsd	-336(%rbp), %xmm0, %xmm0
	vmovsd	-440(%rbp), %xmm2
	vsubsd	-400(%rbp), %xmm2, %xmm3
	vaddsd	-400(%rbp), %xmm2, %xmm2
	vminsd	%xmm3, %xmm1, %xmm14
	vmaxsd	%xmm2, %xmm0, %xmm15
	cmpq	$0, -88(%rbp)
	je	.Lhllc
	cmpq	$0, (%r14)
	jne	.Lhll
	cmpq	$0, 8(%r14)
	je	.Lhllc

.Lhll:
	vucomisd %xmm13, %xmm14
	ja	.Luseleft
	vucomisd %xmm13, %xmm15
	jb	.Luseright
	vmulsd	%xmm14, %xmm15, %xmm8
	vsubsd	%xmm14, %xmm15, %xmm9
	HLLK	-488, -528, -568, -608, 0
	HLLK	-480, -520, -560, -600, 8
	HLLK	-472, -512, -552, -592, 16
	HLLK	-464, -504, -544, -584, 24
	HLLK	-456, -496, -536, -576, 32
	jmp	.Lvisc

.Lhllc:
	vucomisd %xmm13, %xmm14
	jae	.Luseleft
	vsubsd	-376(%rbp), %xmm14, %xmm0
	vmulsd	-384(%rbp), %xmm0, %xmm1
	vsubsd	-440(%rbp), %xmm15, %xmm2
	vmulsd	-448(%rbp), %xmm2, %xmm3
	vsubsd	%xmm1, %xmm3, %xmm4
	vmovsd	-448(%rbp), %xmm5
	vmulsd	-440(%rbp), %xmm5, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	-384(%rbp), %xmm6
	vmulsd	-376(%rbp), %xmm6, %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vaddsd	-352(%rbp), %xmm5, %xmm5
	vsubsd	-416(%rbp), %xmm5, %xmm5
	vdivsd	%xmm4, %xmm5, %xmm9
	vsubsd	-376(%rbp), %xmm9, %xmm10
	vmulsd	%xmm10, %xmm1, %xmm10
	vaddsd	-352(%rbp), %xmm10, %xmm10
	vucomisd %xmm13, %xmm9
	jb	.Lqsneg
	vmovapd	%xmm14, %xmm8
	lea	-384(%rbp), %rax
	lea	-488(%rbp), %rdx
	lea	-568(%rbp), %rcx
	jmp	.Lstar
.Lqsneg:
	vucomisd %xmm13, %xmm15
	jb	.Luseright
	vmovapd	%xmm15, %xmm8
	lea	-448(%rbp), %rax
	lea	-528(%rbp), %rdx
	lea	-608(%rbp), %rcx

.Lstar:
	vsubsd	%xmm9, %xmm8, %xmm11
	vsubsd	8(%rax), %xmm8, %xmm12
	vdivsd	%xmm11, %xmm12, %xmm12
	vmulsd	(%rax), %xmm12, %xmm0
	vmulsd	%xmm9, %xmm0, %xmm1
	vmovsd	(%rax), %xmm2
	vmulsd	16(%rax), %xmm2, %xmm2
	vmulsd	%xmm12, %xmm2, %xmm2
	vmovsd	(%rax), %xmm3
	vmulsd	24(%rax), %xmm3, %xmm3
	vmulsd	%xmm12, %xmm3, %xmm3
	vmulsd	40(%rax), %xmm12, %xmm4
	vmulsd	%xmm9, %xmm10, %xmm5
	vmovsd	32(%rax), %xmm6
	vmulsd	8(%rax), %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm11, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vsubsd	(%rcx), %xmm0, %xmm0
	vmulsd	%xmm8, %xmm0, %xmm0
	vaddsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)
	vsubsd	8(%rcx), %xmm1, %xmm1
	vmulsd	%xmm8, %xmm1, %xmm1
	vaddsd	8(%rdx), %xmm1, %xmm1
	vmovsd	%xmm1, 8(%r15)
	vsubsd	16(%rcx), %xmm2, %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vaddsd	16(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, 16(%r15)
	vsubsd	24(%rcx), %xmm3, %xmm3
	vmulsd	%xmm8, %xmm3, %xmm3
	vaddsd	24(%rdx), %xmm3, %xmm3
	vmovsd	%xmm3, 24(%r15)
	vsubsd	32(%rcx), %xmm4, %xmm4
	vmulsd	%xmm8, %xmm4, %xmm4
	vaddsd	32(%rdx), %xmm4, %xmm4
	vmovsd	%xmm4, 32(%r15)
	jmp	.Lvisc

.Luseleft:
	lea	-488(%rbp), %rax
	jmp	.Lcopyf
.Luseright:
	lea	-528(%rbp), %rax
.Lcopyf:
	vmovupd	(%rax), %ymm0
	vmovupd	%ymm0, (%r15)
	vmovsd	32(%rax), %xmm0
	vmovsd	%xmm0, 32(%r15)
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15)
	vmovsd	%xmm0, 8(%r15)
	vmovsd	%xmm0, 16(%r15)
	vmovsd	%xmm0, 24(%r15)
	vmovsd	%xmm0, 32(%r15)

.Lvisc:
	lea	-56(%r13), %rdi
	lea	-384(%rbp), %rsi
	lea	-568(%rbp), %rdx
	lea	-488(%rbp), %rcx
	call	.Lprep
	mov	%r13, %rdi
	lea	-448(%rbp), %rsi
	lea	-608(%rbp), %rdx
	lea	-528(%rbp), %rcx
	call	.Lprep
	vmovsd	-48(%r13), %xmm0
	vsubsd	8(%r13), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	-72(%rbp), %xmm0, %xmm0
	VISCK	-568, -608, 0
	VISCK	-560, -600, 8
	VISCK	-552, -592, 16
	VISCK	-544, -584, 24
	VISCK	-536, -576, 32
	add	$56, %r13
	add	$40, %r15
	add	$8, %r14
	mov	-80(%rbp), %rax
	sub	%rbx, %rax
	mov	%rax, %rbx
	inc	%r12
	cmp	-96(%rbp), %r12
	jle	.Lloop
	vzeroupper
	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

# prep: rdi = raw 7-double state, rsi = out state (rho,u,v,w,p,E,c),
#       rdx = out conserved[5], rcx = out physical flux[5]
.Lprep:
	vmovsd	(%rdi), %xmm0
	vmovsd	8(%rdi), %xmm1
	vmovsd	16(%rdi), %xmm2
	vmovsd	24(%rdi), %xmm3
	vmovsd	32(%rdi), %xmm4
	vmovsd	40(%rdi), %xmm5
	vmovsd	48(%rdi), %xmm6
	vmulsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm0, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lhalf(%rip), %xmm0, %xmm5
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm0, (%rsi)
	vmovsd	%xmm1, 8(%rsi)
	vmovsd	%xmm2, 16(%rsi)
	vmovsd	%xmm3, 24(%rsi)
	vmovsd	%xmm4, 32(%rsi)
	vmovsd	%xmm5, 40(%rsi)
	vmovsd	%xmm7, 48(%rsi)
	vmovsd	%xmm0, (%rdx)
	vmulsd	%xmm1, %xmm0, %xmm8
	vmovsd	%xmm8, 8(%rdx)
	vmulsd	%xmm2, %xmm0, %xmm9
	vmovsd	%xmm9, 16(%rdx)
	vmulsd	%xmm3, %xmm0, %xmm10
	vmovsd	%xmm10, 24(%rdx)
	vmovsd	%xmm5, 32(%rdx)
	vmovsd	%xmm8, (%rcx)
	vmulsd	%xmm1, %xmm8, %xmm11
	vaddsd	%xmm4, %xmm11, %xmm11
	vmovsd	%xmm11, 8(%rcx)
	vmulsd	%xmm2, %xmm8, %xmm11
	vmovsd	%xmm11, 16(%rcx)
	vmulsd	%xmm3, %xmm8, %xmm11
	vmovsd	%xmm11, 24(%rcx)
	vaddsd	%xmm4, %xmm5, %xmm11
	vmulsd	%xmm1, %xmm11, %xmm11
	vmovsd	%xmm11, 32(%rcx)
	ret

# flatj: rdi = pointer to cell j; returns coefficient value for j in xmm0
.Lflatj:
	vmovsd	88(%rdi), %xmm1
	vsubsd	-24(%rdi), %xmm1, %xmm1
	vandpd	.Labsmask(%rip), %xmm1, %xmm1
	vmovsd	144(%rdi), %xmm2
	vsubsd	-80(%rdi), %xmm2, %xmm2
	vandpd	.Labsmask(%rip), %xmm2, %xmm2
	vmaxsd	.Ltiny99(%rip), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm1, %xmm2
	vmovsd	40(%rdi), %xmm3
	vmulsd	32(%rdi), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm1, %xmm3
	vmovsd	64(%rdi), %xmm4
	vmovsd	-48(%rdi), %xmm5
	vucomisd %xmm5, %xmm4
	jae	.Lflat1
	vmovsd	.Lc085(%rip), %xmm6
	vsubsd	%xmm2, %xmm6, %xmm6
	vmovsd	.Lc085(%rip), %xmm7
	vsubsd	.Lc075(%rip), %xmm7, %xmm7
	vdivsd	%xmm7, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vminsd	.Lone(%rip), %xmm6, %xmm6
	vmovsd	.Lc075(%rip), %xmm7
	vsubsd	%xmm3, %xmm7, %xmm7
	vdivsd	.Lhalf(%rip), %xmm7, %xmm7
	vminsd	.Lone(%rip), %xmm7, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm0
	ret
.Lflat1:
	vmovsd	.Lone(%rip), %xmm0
	ret

# flatten: rdi = cell c pointer; returns coefficient in xmm0
.Lflatten:
	sub	$56, %rdi
	call	.Lflatj
	vmovapd	%xmm0, %xmm8
	add	$56, %rdi
	call	.Lflatj
	vminsd	%xmm0, %xmm8, %xmm8
	add	$56, %rdi
	call	.Lflatj
	vminsd	%xmm0, %xmm8, %xmm0
	sub	$56, %rdi
	ret

# recon: rdi = cell pointer, rsi = out buffer (right[0..6], left[7..13])
.Lrecon:
	call	.Lflatten
	vmovapd	%xmm0, %xmm15
	vmovsd	.Lone(%rip), %xmm14
	vsubsd	%xmm15, %xmm14, %xmm14
	mov	%rdi, %rax
	mov	%rsi, %rdx
	mov	$7, %ecx
.Lrv:
	vmovsd	-112(%rax), %xmm0
	vmovsd	-56(%rax), %xmm1
	vmovsd	(%rax), %xmm2
	vmovsd	56(%rax), %xmm3
	vmovsd	112(%rax), %xmm4
	# b1
	vaddsd	%xmm1, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm6
	vaddsd	%xmm2, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.Lk1312(%rip), %xmm6, %xmm6
	vaddsd	%xmm5, %xmm5, %xmm7
	vsubsd	%xmm7, %xmm0, %xmm7
	vaddsd	%xmm2, %xmm2, %xmm8
	vaddsd	%xmm2, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lquarter(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm10
	# b2
	vaddsd	%xmm2, %xmm2, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.Lk1312(%rip), %xmm6, %xmm6
	vsubsd	%xmm3, %xmm1, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lquarter(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm11
	# b3
	vaddsd	%xmm3, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm2, %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.Lk1312(%rip), %xmm6, %xmm6
	vaddsd	%xmm2, %xmm2, %xmm8
	vaddsd	%xmm2, %xmm8, %xmm8
	vaddsd	%xmm5, %xmm5, %xmm7
	vsubsd	%xmm7, %xmm8, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lquarter(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm12
	# tau and c_k
	vsubsd	%xmm12, %xmm10, %xmm5
	vandpd	.Labsmask(%rip), %xmm5, %xmm5
	vaddsd	.Leps36(%rip), %xmm10, %xmm10
	vdivsd	%xmm10, %xmm5, %xmm10
	vaddsd	.Lone(%rip), %xmm10, %xmm10
	vaddsd	.Leps36(%rip), %xmm11, %xmm11
	vdivsd	%xmm11, %xmm5, %xmm11
	vaddsd	.Lone(%rip), %xmm11, %xmm11
	vaddsd	.Leps36(%rip), %xmm12, %xmm12
	vdivsd	%xmm12, %xmm5, %xmm12
	vaddsd	.Lone(%rip), %xmm12, %xmm12
	# right face
	vmulsd	.Lw01(%rip), %xmm10, %xmm13
	vmulsd	.Lw06(%rip), %xmm11, %xmm9
	vmulsd	.Lw03(%rip), %xmm12, %xmm8
	vmulsd	.Ltwo(%rip), %xmm0, %xmm5
	vmulsd	.Lseven(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmulsd	.Leleven(%rip), %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	.Lsix(%rip), %xmm5, %xmm5
	vmulsd	%xmm13, %xmm5, %xmm5
	vmulsd	.Lfive(%rip), %xmm2, %xmm6
	vsubsd	%xmm1, %xmm6, %xmm6
	vmulsd	.Ltwo(%rip), %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vdivsd	.Lsix(%rip), %xmm6, %xmm6
	vmulsd	%xmm9, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	.Ltwo(%rip), %xmm2, %xmm6
	vmulsd	.Lfive(%rip), %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vsubsd	%xmm4, %xmm6, %xmm6
	vdivsd	.Lsix(%rip), %xmm6, %xmm6
	vmulsd	%xmm8, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm9, %xmm13, %xmm13
	vaddsd	%xmm8, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm5, %xmm13
	# left face
	vmulsd	.Lw03(%rip), %xmm10, %xmm10
	vmulsd	.Lw06(%rip), %xmm11, %xmm11
	vmulsd	.Lw01(%rip), %xmm12, %xmm12
	vmulsd	.Lfive(%rip), %xmm1, %xmm5
	vsubsd	%xmm0, %xmm5, %xmm5
	vmulsd	.Ltwo(%rip), %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	.Lsix(%rip), %xmm5, %xmm5
	vmulsd	%xmm10, %xmm5, %xmm5
	vmulsd	.Ltwo(%rip), %xmm1, %xmm6
	vmulsd	.Lfive(%rip), %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.Lsix(%rip), %xmm6, %xmm6
	vmulsd	%xmm11, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	.Leleven(%rip), %xmm2, %xmm6
	vmulsd	.Lseven(%rip), %xmm3, %xmm7
	vsubsd	%xmm7, %xmm6, %xmm6
	vmulsd	.Ltwo(%rip), %xmm4, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vdivsd	.Lsix(%rip), %xmm6, %xmm6
	vmulsd	%xmm12, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm12, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm5, %xmm5
	# mix with cell value
	vmulsd	%xmm2, %xmm14, %xmm7
	vmulsd	%xmm15, %xmm13, %xmm13
	vaddsd	%xmm7, %xmm13, %xmm13
	vmulsd	%xmm15, %xmm5, %xmm5
	vaddsd	%xmm7, %xmm5, %xmm5
	# monotonicity
	vsubsd	%xmm2, %xmm13, %xmm8
	vsubsd	%xmm5, %xmm2, %xmm9
	vmulsd	%xmm9, %xmm8, %xmm8
	vxorpd	%xmm9, %xmm9, %xmm9
	vcmplesd %xmm9, %xmm8, %xmm8
	vblendvpd %xmm8, %xmm2, %xmm13, %xmm13
	vblendvpd %xmm8, %xmm2, %xmm5, %xmm5
	vmovsd	%xmm13, (%rdx)
	vmovsd	%xmm5, 56(%rdx)
	add	$8, %rax
	add	$8, %rdx
	dec	%ecx
	jnz	.Lrv
	# floors
	vmovsd	(%rsi), %xmm0
	vmaxsd	-56(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	vmovsd	56(%rsi), %xmm0
	vmaxsd	-56(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, 56(%rsi)
	vmovsd	32(%rsi), %xmm0
	vmaxsd	-64(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, 32(%rsi)
	vmovsd	88(%rsi), %xmm0
	vmaxsd	-64(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, 88(%rsi)
	ret

	.size	spark_faceflux, .-spark_faceflux

	.section .rodata
	.balign 16
.Labsmask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.balign 8
.Lone:		.double 1.0
.Lhalf:		.double 0.5
.Lquarter:	.double 0.25
.Ltwo:		.double 2.0
.Lfive:		.double 5.0
.Lsix:		.double 6.0
.Lseven:	.double 7.0
.Leleven:	.double 11.0
.Lk1312:	.double 1.0833333333333333
.Leps36:	.double 1e-36
.Ltiny99:	.double 1e-99
.Lc085:		.double 0.85
.Lc075:		.double 0.75
.Lw01:		.double 0.1
.Lw03:		.double 0.3
.Lw06:		.double 0.6

	.section .note.GNU-stack,"",@progbits
