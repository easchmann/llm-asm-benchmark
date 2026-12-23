	.text
	.globl mm2
	.type mm2, @function

mm2:
	# Prologue
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# At this point, stack layout (from top):
	# rsp+0:  r15
	# rsp+8:  r14
	# rsp+16: r13
	# rsp+24: r12
	# rsp+32: rbp
	# rsp+40: rbx
	# rsp+48: padding/alignment (implicit from push)
	# The original stack pointer had:
	# rsp+0: return address
	# rsp+8: alpha (xmm0 is in reg, but alpha was also passed? No, alpha in xmm0)
	# Wait, System V:
	# Args: rdi, rsi, rdx, rcx, r8, r9, xmm0, xmm1, then stack
	# 1: ni (rdi)
	# 2: nj (rsi)
	# 3: nk (rdx)
	# 4: nl (rcx)
	# 5: tmp (r8)
	# 6: A (r9)
	# 7: B (stack + 8) -- 8 bytes after return address?
	#    Actually:
	#    Callers:
	#    push arg6
	#    push arg5
	#    ...
	#    At function entry, RSP points to return address.
	#    [RSP+8] is arg6 (B)
	#    [RSP+16] is arg7 (C)
	#    [RSP+24] is arg8 (D)
	#    [RSP+32] is alpha (if passed in memory? No, alpha is in xmm0)
	#    Wait, let's re-verify System V ABI.
	#    Integers: rdi, rsi, rdx, rcx, r8, r9.
	#    Floats: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7.
	#    If there are more args, they go on stack.
	#    Here we have 8 args total.
	#    1. ni (long) -> rdi
	#    2. nj (long) -> rsi
	#    3. nk (long) -> rdx
	#    4. nl (long) -> rcx
	#    5. tmp (ptr) -> r8
	#    6. A (ptr) -> r9
	#    7. B (ptr) -> stack (8 bytes past return address)
	#    8. C (ptr) -> stack (16 bytes past return address)
	#    9. D (ptr) -> stack (24 bytes past return address)
	#    alpha (double) -> xmm0
	#    beta (double) -> xmm1
    
    # So:
    # B is at [rsp+8] (before pushes)
    # C is at [rsp+16]
    # D is at [rsp+24]
    
    # We pushed 6 registers.
    # Current RSP = Old RSP - 48.
    # So Old RSP = RSP + 48.
    # B is at Old RSP + 8 = RSP + 56.
    # C is at Old RSP + 16 = RSP + 64.
    # D is at Old RSP + 24 = RSP + 72.

	movq 56(%rsp), %r10   # B
	movq 64(%rsp), %r11   # C
	movq 72(%rsp), %r12   # D

	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

	# ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9, B=r10, C=r11, D=r12

	# Phase 1: tmp = alpha * A * B
	# tmp is ni x nj
	# A is ni x nk
	# B is nk x nj
	movq $0, %rbx          # i
.Lp1i:
	cmpq %rdi, %rbx
	jge .Lp1done

	# r13 = &tmp[i][0]
	movq %rbx, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r8, %rax
	movq %rax, %r13

	# r14 = &A[i][0]
	movq %rbx, %rax
	imulq %rdx, %rax
	shlq $3, %rax
	addq %r9, %rax
	movq %rax, %r14

	# Zero out tmp[i][0..nj-1]
	# nj = rsi
	movq %rsi, %rcx
	andq $-4, %rcx         # rcx = nj & ~3 (vector part length)
	
	# Vector part
	movq %r13, %rax
	movq %rcx, %rdx
	shrq $3, %rdx          # number of 32-byte chunks? No, 32 bytes = 4 doubles.
                          # Wait, ymm is 256 bits = 32 bytes = 4 doubles.
                          # So we need (nj & ~3) / 4 iterations.
                          # rcx is length in doubles.
                          # Let's use a counter.
	movq %rcx, %r15        # r15 = count of doubles in vector part
	shrq $2, %r15          # r15 = count of 4-double chunks
	vxorps %ymm4, %ymm4, %ymm4
.Lz1v:
	testq %r15, %r15
	jle .Lz1vd
	vmovups %ymm4, 0(%rax)
	addq $32, %rax
	decq %r15
	jmp .Lz1v
.Lz1vd:

	# Scalar tail
	movq %rsi, %rcx        # total nj
	subq $rcx, %rcx        # rcx = 0? No.
	# Tail count = nj - (nj & ~3)
	movq %rsi, %rcx
	andq $-4, %rax         # rax = nj & ~3
	subq %rax, %rcx        # rcx = tail count
.Lz1s:
	testq %rcx, %rcx
	jle .Lz1sd
	movsd %xmm4, 0(%rax)
	addq $8, %rax
	decq %rcx
	jmp .Lz1s
.Lz1sd:

	# k-loop: tmp[i][j] += alpha * A[i][k] * B[k][j]
	movq $0, %rbp          # k
.Lp1k:
	cmpq %rdx, %rbp        # nk
	jge .Lp1kd

	# s = alpha * A[i][k]
	movq %rbp, %rax
	imulq %rdx, %rax       # No, A row length is nk.
	# Wait, A is ni x nk. Row i starts at i*nk.
	# Element (i,k) is at i*nk + k.
	# r14 points to start of row i of A.
	# So A[i][k] is at r14 + k*8.
	shlq $3, %rax          # rax = k * 8
	addq %r14, %rax
	movsd 0(%rax), %xmm5
	vmulps %ymm2, %ymm5, %ymm5   # ymm5 = alpha * A[i][k] (broadcast)
	# Wait, vmulps with ymm2 (broadcast alpha) and xmm5? 
	# vmulps ymm, xmm -> ymm result?
	# If I want ymm5 to be the broadcasted scalar, I should use vbroadcastsd.
	# Let's do:
	vmulsd %xmm2, %xmm5, %xmm5  # xmm5 = alpha * A[i][k]
	vbroadcastsd %xmm5, %ymm5   # ymm5 = scalar broadcast

	# r15 = &B[k][0]
	# B is nk x nj. Row k starts at k*nj.
	movq %rbp, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r10, %rax
	movq %rax, %r15

	# Vector part: j from 0 to (nj & -4)
	movq %r13, %rax        # rax = &tmp[i][0]
	movq %rsi, %rcx        # nj
	andq $-4, %rcx
	shrq $2, %rcx          # rcx = number of 4-double chunks
.Lp1iv:
	testq %rcx, %rcx
	jle .Lp1ivd
	vmovups 0(%r15), %ymm6
	vmulps %ymm5, %ymm6, %ymm6
	vaddps 0(%rax), %ymm6, %ymm7
	vmovups %ymm7, 0(%rax)
	addq $32, %rax
	addq $32, %r15
	decq %rcx
	jmp .Lp1iv
.Lp1ivd:

	# Scalar tail: j from (nj & -4) to nj
	movq %rsi, %rcx
	andq $-4, %rax         # rax = nj & ~3
	subq %rax, %rcx        # rcx = tail count
	# But rax was destroyed? No, rax holds start of tmp row.
	# We need the start address of the tail.
	# Tail starts at tmp[i][nj & ~3].
	movq %r13, %rax
	movq %rsi, %rcx
	andq $-4, %rcx
	shlq $3, %rcx
	addq %rax, %rcx        # rcx = address of tail start
.Lp1is:
	movq %rsi, %rax
	andq $-4, %rax
	movq %rsi, %r11        # save nj
	subq %rax, %r11        # r11 = tail count
	testq %r11, %r11
	jle .Lp1isd
	# Use rcx as address pointer
	vmovsd 0(%rcx), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	# Add to tmp
	# tmp tail start is rcx
	vaddsd 0(%rcx), %xmm6, %xmm7
	movsd %xmm7, 0(%rcx)
	addq $8, %rcx
	decq %r11
	jmp .Lp1is
.Lp1isd:
	addq $1, %rbp
	jmp .Lp1k
.Lp1kd:
	addq $1, %rbx
	jmp .Lp1i
.Lp1done:

	# Phase 2: D = beta * D + tmp * C
	# D is ni x nl
	# tmp is ni x nj
	# C is nj x nl
	movq $0, %rbx          # i
.Lp2i:
	cmpq %rdi, %rbx
	jge .Lp2done

	# r13 = &tmp[i][0]
	movq %rbx, %rax
	imulq %rsi, %rax
	shlq $3, %rax
	addq %r8, %rax
	movq %rax, %r13

	# r14 = &D[i][0]
	movq %rbx, %rax
	imulq %rcx, %rax       # nl
	shlq $3, %rax
	addq %r12, %rax
	movq %rax, %r14

	# Scale D[i] by beta
	# D row length = nl (rcx)
	movq %rcx, %r15
	andq $-4, %r15         # r15 = vector part length
	movq %r14, %rax        # rax = &D[i][0]
	movq %r15, %rdx
	shrq $2, %rdx
.Ls2v:
	testq %rdx, %rdx
	jle .Ls2vd
	vmovups 0(%rax), %ymm6
	vmulps %ymm3, %ymm6, %ymm6
	vmovups %ymm6, 0(%rax)
	addq $32, %rax
	decq %rdx
	jmp .Ls2v
.Ls2vd:

	# Scalar tail
	movq %rcx, %rcx
	andq $-4, %rax         # rax = nl & ~3
	subq %rax, %rcx        # rcx = tail count
.Ls2s:
	testq %rcx, %rcx
	jle .Ls2sd
	# Need address of tail
	movq %r14, %rax
	movq %rcx, %r15
	andq $-4, %r15
	shlq $3, %r15
	addq %rax, %r15        # r15 = tail address
	vmovsd 0(%r15), %xmm6
	vmulsd %xmm3, %xmm6, %xmm6
	movsd %xmm6, 0(%r15)
	addq $8, %r15
	decq %rcx
	jmp .Ls2s
.Ls2sd:

	# j-loop: D[i][l] += tmp[i][j] * C[j][l]
	# j from 0 to nj-1
	movq $0, %rbp
.Lp2j:
	cmpq %rsi, %rbp
	jge .Lp2jd

	# r15 = &C[j][0]
	# C is nj x nl. Row j starts at j*nl.
	movq %rbp, %rax
	imulq %rcx, %rax
	shlq $3, %rax
	addq %r11, %rax
	movq %rax, %r15

	# s = tmp[i][j]
	movq %rbp, %rax
	shlq $3, %rax
	addq %r13, %rax
	movsd 0(%rax), %xmm5
	vbroadcastsd %xmm5, %ymm5

	# Vector part: l from 0 to (nl & -4)
	movq %r14, %rax        # rax = &D[i][0]
	movq %rcx, %rcx        # nl
	andq $-4, %rcx
	shrq $2, %rcx
.Lp2jv:
	testq %rcx, %rcx
	jle .Lp2jvd
	vmovups 0(%r15), %ymm6
	vmulps %ymm5, %ymm6, %ymm6
	vaddps 0(%rax), %ymm6, %ymm7
	vmovups %ymm7, 0(%rax)
	addq $32, %rax
	addq $32, %r15
	decq %rcx
	jmp .Lp2jv
.Lp2jvd:

	# Scalar tail: l from (nl & -4) to nl
	movq %rcx, %rax
	andq $-4, %rax         # rax = nl & ~3
	movq %rcx, %rcx
	subq %rax, %rcx        # rcx = tail count
	movq %r14, %r15
	movq %rax, %rax
	shlq $3, %rax
	addq %r15, %r15        # r15 = tail address
.Lp2js:
	testq %rcx, %rcx
	jle .Lp2jsd
	vmovsd 0(%r15), %xmm6
	vmulsd %xmm5, %xmm6, %xmm6
	vaddsd 0(%r15), %xmm6, %xmm7
	movsd %xmm7, 0(%r15)
	addq $8, %r15
	decq %rcx
	jmp .Lp2js
.Lp2jsd:
	addq $1, %rbp
	jmp .Lp2j
.Lp2jd:
	addq $1, %rbx
	jmp .Lp2i
.Lp2done:

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size mm2, .-mm2
