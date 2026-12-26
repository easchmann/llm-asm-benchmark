	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y, xmm0=alpha, xmm1=beta
	# Save alpha, beta on stack
	push %rbp
	sub $32, %rsp
	movsd %xmm0, (%rsp)
	movsd %xmm1, 8(%rsp)

	mov %rdi, %r10    # n
	mov %rsi, %r11    # A ptr (current row start)
	mov %rdx, %r12    # B ptr (current row start)
	mov %rcx, %r13    # tmp ptr
	mov %r8, %r14     # x ptr
	mov %r9, %r15     # y ptr

	# rax = n & -4
	mov %r10, %rax
	and $-4, %rax

	xor %r16, %r16    # i = 0

.Lrow:
	cmp %r10, %r16
	jae .Lend

	# Clear accumulators
	vpxor %ymm0, %ymm0, %ymm0
	vpxor %ymm1, %ymm1, %ymm1

	# Vector loop: 4 doubles at a time
	mov %rax, %r17     # count of vector elements (already multiple of 4)
	shr $2, %r17       # number of iterations
	xor %r18, %r18     # iteration index

.Lvec:
	test %r17, %r17
	je .Lvec_end

	# Offset = r18 * 4 * 8 = r18 * 32 bytes
	# Use lea with scale 1 and pre-computed offset, or use scale factor 1 with r18*4*8
	# Since we can't use scale 32, we compute offset differently:
	# We'll use a counter that directly gives byte offset
	# Actually, let's just increment pointers by 32 each iteration
	
	# Load x[j..j+3], A[i][j..j+3], B[i][j..j+3]
	vmovupd (%r14, %r18, 8*4), %ymm2    # x + 32*r18  -> but scale must be 1,2,4,8
	# We need to handle this differently. Let's use separate offset registers.
	
.Lvec:
	test %r17, %r17
	je .Lvec_end

	# Compute offsets
	mov %r18, %rax
	shl $5, %rax         # rax = r18 * 32
	lea (%r14, %rax), %r19   # x + 32*r18
	lea (%r11, %rax), %r20   # A row + 32*r18
	lea (%r12, %rax), %r21   # B row + 32*r18

	vmovupd (%r19), %ymm2    # x[j..j+3]
	vmovupd (%r20), %ymm3    # A[i][j..j+3]
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm0, %ymm0

	vmovupd (%r21), %ymm3    # B[i][j..j+3]
	vmulpd %ymm2, %ymm3, %ymm3
	vaddpd %ymm3, %ymm1, %ymm1

	inc %r18
	dec %r17
	jmp .Lvec

.Lvec_end:
	# Reduce ymm0 to scalar sum
	vextractf128 $1, %ymm0, %xmm2
	vaddpd %xmm2, %xmm0, %xmm0
	vhaddpd %xmm0, %xmm0, %xmm0
	# xmm0 = [sumA, sumA]

	vextractf128 $1, %ymm1, %xmm2
	vaddpd %xmm2, %xmm1, %xmm1
	vhaddpd %xmm1, %xmm1, %xmm1
	# xmm1 = [sumB, sumB]

	# Scalar loop for remaining elements
	mov %rax, %r17     # rax = n & -4, start scalar from here
	mov %r10, %r18     # end at n

.Lscalar:
	cmp %r18, %r17
	jae .Lscalar_end

	lea (%r14, %r17, 8), %rax
	lea (%r11, %r17, 8), %rcx
	lea (%r12, %r17, 8), %rdx

	movsd (%rax), %xmm2
	movsd (%rcx), %xmm3
	vmulpd %xmm3, %xmm2, %xmm3
	vaddpd %xmm3, %xmm0, %xmm0

	movsd (%rdx), %xmm3
	vmulpd %xmm3, %xmm2, %xmm3
	vaddpd %xmm3, %xmm1, %xmm1

	inc %r17
	jmp .Lscalar

.Lscalar_end:
	# Store tmp[i] = sumA (xmm0)
	lea (%r13, %r16, 8), %rax
	movsd %xmm0, (%rax)

	# y[i] = alpha * sumA + beta * sumB
	movsd (%rsp), %xmm2
	movsd 8(%rsp), %xmm3
	vmulpd %xmm2, %xmm0, %xmm2
	vmulpd %xmm3, %xmm1, %xmm3
	vaddpd %xmm3, %xmm2, %xmm2

	lea (%r15, %r16, 8), %rax
	movsd %xmm2, (%rax)

	# Advance row pointers
	lea (%r11, %r10, 8), %r11
	lea (%r12, %r10, 8), %r12

	inc %r16
	jmp .Lrow

.Lend:
	vzeroupper
	add $32, %rsp
	pop %rbp
	ret

	.size gesummv, .-gesummv
