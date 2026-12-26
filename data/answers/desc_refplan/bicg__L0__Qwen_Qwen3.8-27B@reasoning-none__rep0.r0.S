	.text
	.globl bicg
	.type bicg, @function
bicg:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$16, %rsp

	# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
	movq	%rdi, %r12         # m
	movq	%rsi, %r13         # n
	movq	%rdx, %r14         # A base
	movq	%rcx, %r15         # s base
	movq	%r8,  %r10         # q base
	movq	%r9,  %r11         # p base
	movq	8(%rsp+16), %rax   # r pointer

	# === Step 1: Clear s[0..m-1] = 0.0 ===
	movq	%r15, %rdx         # rdx = current s pos
	movq	%r12, %rax
	shr	%rax, 2
	jz	.Lclear_tail
.Lclear_vec:
	vmovups	.LLC_zero(%rip), (%rdx)
	addq	$32, %rdx
	dec	%rax
	jnz	.Lclear_vec
.Lclear_tail:
	movq	%r12, %rax
	andq	$3, %rax
	jz	.Lclear_done
.Lclear_scalar:
	movsd	.LLC_zero(%rip), (%rdx)
	addq	$8, %rdx
	dec	%rax
	jnz	.Lclear_scalar
.Lclear_done:

	# === Step 2: Row loop ===
	movq	%r13, %rcx         # rcx = remaining rows
	jz	.Lfinish
	movq	%r14, %r16         # r16 = A current row start
	movq	%r10, %r8          # r8 = q current
	movq	%r11, %r9          # r9 = p base (p doesn't change per row, we index into it)

.Lrow:
	vzeroall	%ymm2           # q accumulator = 0
	vbroadcastsd	(%rax), %ymm3  # ymm3 = r[i] broadcast
	addq	$8, %rax           # r++

	# Save s base for this row
	movq	%r15, %r17         # r17 = s base (will restore after row)

	# Vector inner loop: 4 doubles at a time
	movq	%r12, %rax
	andq	$-4, %rax
	jz	.Lrow_scalar
	movq	%rax, %rcx         # rcx = num 4-vec iterations

.Lrow_vec:
	vmovups	(%r16), %ymm4    # A[i][j..j+3]
	vmovups	(%r9), %ymm5     # p[j..j+3]
	vmulpd	%ymm5, %ymm4     # ymm4 = A * p
	vaddpd	%ymm4, %ymm2     # ymm2 += A*p

	vmovpd	%ymm4, %xmm0     # save A (low) -- no, need full A again for A*r
	# Reload A for A*r[i]
	vmovups	(%r16), %ymm5    # ymm5 = A again
	vmulpd	%ymm3, %ymm5     # ymm5 = A * r[i]
	vmovupd	(%r17), %ymm6    # s[j..j+3]
	vaddpd	%ymm5, %ymm6     # s += A*r[i]
	vmovupd	%ymm6, (%r17)    # store s

	addq	$32, %r16          # A += 4 doubles
	addq	$32, %r9           # p += 4 doubles
	addq	$32, %r17          # s += 4 doubles (within row)
	dec	%rcx
	jnz	.Lrow_vec

	# Restore s base for next row
	movq	%r15, %r17

.Lrow_scalar:
	movq	%r12, %rax
	andq	$3, %rax
	jz	.Lrow_store_q
.Lrow_scalar_loop:
	vmovsd	(%r16), %xmm4
	vmulsd	(%r9), %xmm4
	vaddsd	%xmm4, %xmm2

	vmovsd	(%r16), %xmm5
	vmulsd	%xmm3, %xmm5
	vmovsd	(%r17), %xmm6
	vaddsd	%xmm5, %xmm6
	vmovsd	%xmm6, (%r17)

	addq	$8, %r16
	addq	$8, %r9
	addq	$8, %r17
	dec	%rax
	jnz	.Lrow_scalar_loop

.Lrow_store_q:
	# Reduce ymm2 -> scalar
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2
	vmovhlps	%xmm2, %xmm4
	vaddsd	%xmm4, %xmm2
	vmovsd	%xmm2, (%r8)

	# Advance row
	movq	%r12, %rax
	shlq	$3, %rax
	addq	%rax, %r16         # next A row
	addq	$8, %r8            # q++
	dec	%r13
	jnz	.Lrow

.Lfinish:
	vzeroupper
	leave
	ret

	.size bicg, .-bicg

	.data
	.align 32
.LLC_zero:
	.zero	32
