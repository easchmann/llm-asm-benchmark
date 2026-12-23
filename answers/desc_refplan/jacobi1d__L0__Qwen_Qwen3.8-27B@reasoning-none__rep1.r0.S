	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	jacobi1d:
	push	rbp
	mov	rbp, rsp

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Half-steps = 2 * tsteps
	mov	rax, rdi
	shl	rax, 1
	mov	rdi, rax              # rdi = 2*tsteps (half-step counter)

	# rsi = n
	# Compute n-1
	mov	r9, rsi
	dec	r9                     # r9 = n - 1

	# r8 = end of vector part: 1 + ((n - 2) & -4)
	# n - 2:
	mov	rax, rsi
	sub	rax, 2
	and	rax, -4
	add	rax, 1
	mov	r8, rax                # r8 = 1 + ((n-2) & -4)

	# Broadcast 3.0 into ymm2
	vmovapd	ymm2, .L30

	# ymm0, ymm1 are temporaries

.Lhalf_loop:
	# src = rdx, dst = rcx
	# Vector part: i from 1 while i < r8, step 4
	mov	rax, 1                 # rax = i
	cmp	rax, r8
	jge	.Lscalar_part

.Lvec_loop:
	# base = src + 8*i
	# We need src[i-1..i+2] at src + 8*i - 8
	#          src[i..i+3]   at src + 8*i
	#          src[i+1..i+4] at src + 8*i + 8
	mov	rax, rdx               # not quite; let's compute with rsi as temp? No, use different approach.
	# Let me use rsi as a temp for the base address computation, but rsi is n.
	# Use rbx? rbx is callee-saved... but the plan says only caller-saved.
	# Let me re-think: I'll use rsi temporarily? No, rsi = n is needed later.
	# Actually, I can compute the address on the fly:
	# base = rdx + 8*rax
	# load src[i-1..i+2]: vmovupd ymm0, [rdx + 8*rax - 8]
	# But AT&T syntax: [rdx + 8*rax - 8]
	vmovupd	ymm0, 8*(%rax,1)-8(%rdx)   # src[i-1..i+2]
	vmovupd	ymm1, 8*(%rax,1)(%rdx)       # src[i..i+3]
	vaddpd	ymm0, ymm1
	vmovupd	ymm1, 8*(%rax,1)+8(%rdx)     # src[i+1..i+4]
	vaddpd	ymm0, ymm1
	vdivpd	ymm0, ymm2
	vmovupd	ymm0, 8*(%rax,1)(%rcx)       # dst[i..i+3]

	add	rax, 4
	cmp	rax, r8
	jl	.Lvec_loop

.Lscalar_part:
	cmp	rax, r9
	je	.Lswap

.Lscalar_loop:
	# dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
	vmovsd	ymm0, 8*(%rax,1)-8(%rdx)   # src[i-1]
	vmovsd	ymm1, 8*(%rax,1)(%rdx)     # src[i]
	vaddpd	ymm0, ymm1
	vmovsd	ymm1, 8*(%rax,1)+8(%rdx)   # src[i+1]
	vaddpd	ymm0, ymm1
	vdivpd	ymm0, ymm2
	vmovsd	ymm0, 8*(%rax,1)(%rcx)     # dst[i]

	add	rax, 1
	cmp	rax, r9
	jl	.Lscalar_loop

.Lswap:
	# Swap rdx and rcx
	xchg	rdx, rcx

	dec	rdi
	jg	.Lhalf_loop

	vzeroupper
	leave
	ret

.L30:
	.data
	.long	0x40080000, 0x40080000, 0x40080000, 0x40080000  # 3.0 as double, 4 times
