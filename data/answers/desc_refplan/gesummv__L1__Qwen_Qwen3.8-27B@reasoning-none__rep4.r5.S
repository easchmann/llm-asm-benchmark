	.text
	.globl gesummv
	.type gesummv, @function

gesummv:
	# System V x86-64:
	# rdi = n
	# rsi = A
	# rdx = B
	# rcx = tmp
	# r8  = x
	# r9  = y
	# xmm0 = alpha
	# xmm1 = beta

	push %rbp
	mov %rsp, %rbp

	# Save alpha and beta to callee-saved area (they're in xmm0/xmm1 which we can't clobber
	# if we want to use them later, but actually we can use them since we'll re-read from stack)
	# Actually, let's save them on stack
	sub $16, %rsp
	movsd %xmm0, 0(%rsp)   # alpha
	movsd %xmm1, 8(%rsp)   # beta

	mov %rdi, %r10        # n
	mov %rsi, %r11        # ptr A (current row)
	mov %rdx, %r12        # ptr B (current row)
	mov %rcx, %r13        # ptr tmp
	mov %r8,  %r14        # ptr x
	mov %r9,  %r15        # ptr y

	# rax = n & ~3 (largest multiple of 4 <= n)
	mov %r10, %rax
	and $-4, %rax

	mov $0, %r16          # i = 0

.Lrow_loop:
	cmp %r10, %r16
	jae .Lend

	# Zero accumulators for this row
	vpxor %ymm2, %ymm2, %ymm2
	vpxor %ymm3, %ymm3, %ymm3

	# Vector loop over j in steps of 4, while j < (n & ~3)
	mov %rax, %r17        # r17 = n & ~3  (number of elements in vector part)
	mov $0, %r18          # j = 0

.Lvec_loop:
	cmp %r17, %r18
	jae .Lvec_done

	# offset in bytes = j * 8
	lea (%r11, %r18, 8), %r19   # A[i][j..j+3]
	lea (%r12, %r18, 8), %r20   # B[i][j..j+3]
	lea (%r14, %r18, 8), %r21   # x[j..j+3]

	vmovupd (%r21), %ymm4        # x[j..j+3]
	vmovupd (%r19), %ymm5        # A[i][j..j+3]
	vmulpd  %ymm4, %ymm5, %ymm5
	vaddpd  %ymm5, %ymm2, %ymm2

	vmovupd (%r20), %ymm5        # B[i][j..j+3]
	vmulpd  %ymm4, %ymm5, %ymm5
	vaddpd  %ymm5, %ymm3, %ymm3

	add $4, %r18
	jmp .Lvec_loop

.Lvec_done:
	# Reduce ymm2 to scalar sum in xmm2
	# ymm2 = [a0, a1, a2, a3]
	# Extract upper 128 bits: xmm3 = [a2, a3]
	vextractf128 $1, %ymm2, %xmm3
	# Add: xmm2 = [a0+a2, a1+a3]
	vaddpd %xmm2, %xmm3, %xmm2
	# Now sum the two elements in xmm2
	# movhlps xmm3, xmm2 -> xmm3 = [a1+a3, a1+a3]
	movhlps %xmm2, %xmm3
	# Add: xmm2 = [a0+a2+a1+a3, a0+a2+a1+a3]
	vaddpd %xmm2, %xmm3, %xmm2
	# xmm2 low = total sum A

	# Same for ymm3
	# ymm3 = [b0, b1, b2, b3]
	vextractf128 $1, %ymm3, %xmm4
	vaddpd %xmm3, %xmm4, %xmm3
	movhlps %xmm3, %xmm4
	vaddpd %xmm3, %xmm4, %xmm3
	# xmm3 low = total sum B

	# Scalar loop for remaining j from (n & ~3) to n-1
	mov %rax, %r17        # start j = n & ~3
	mov %r10, %r18        # end j = n

.Lscalar_loop:
	cmp %r18, %r17
	jae .Lscalar_done

	lea (%r11, %r17, 8), %r19   # A[i][j]
	lea (%r12, %r17, 8), %r20   # B[i][j]
	lea (%r14, %r17, 8), %r21   # x[j]

	movsd (%r21), %xmm4        # x[j]
	movsd (%r19), %xmm5        # A[i][j]
	vmulpd %xmm4, %xmm5, %xmm5
	vaddpd %xmm5, %xmm2, %xmm2

	movsd (%r20), %xmm5        # B[i][j]
	vmulpd %xmm4, %xmm5, %xmm5
	vaddpd %xmm5, %xmm3, %xmm3

	inc %r17
	jmp .Lscalar_loop

.Lscalar_done:
	# tmp[i] = sumA (xmm2 low)
	lea (%r13, %r16, 8), %r19
	movsd %xmm2, (%r19)

	# y[i] = alpha * sumA + beta * sumB
	movsd 0(%rsp), %xmm4        # alpha
	vmulpd %xmm2, %xmm4, %xmm4
	movsd 8(%rsp), %xmm5        # beta
	vmulpd %xmm3, %xmm5, %xmm5
	vaddpd %xmm4, %xmm5, %xmm4

	lea (%r15, %r16, 8), %r19
	movsd %xmm4, (%r19)

	# Advance row pointers by n*8 bytes
	lea (%r11, %r10, 8), %r11
	lea (%r12, %r10, 8), %r12

	inc %r16
	jmp .Lrow_loop

.Lend:
	vzeroupper
	leave
	ret

	.size gesummv, .-gesummv
