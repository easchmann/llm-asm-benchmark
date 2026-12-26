# prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 System V, AVX2 (no AVX-512).
#
# out[i] = a[0] + a[1] + ... + a[i]  (inclusive prefix sum).
# 64-bit addition is associative modulo 2^64, so a lane-reordered
# vector scan is bit-exact against the scalar specification.
#
# Main loop: 4 qwords (32 bytes) per iteration with AVX2.
# Block [p, q, r, s] is scanned in registers (per-lane shift + adds,
# cross-lane vpermq broadcast, vpblendd), then the running carry
# (total before the block) is broadcast in %ymm3 and added once per
# block: the serial chain is one carry update per 4 elements.
# Remainder (n & 3), at most 3 elements, handled by a scalar loop.
#
# NOTE on the pair scan: vpslldq (shift LEFT, zeros enter from the
# low bytes) maps [p, q] -> [0, p] within each 128-bit lane, which is
# what an add-with-previous-lane scan needs.  vpsrldq would instead
# give [q, 0] (destroying the low qword) and is WRONG here.

	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# %rdi = n, %rsi = a, %rdx = out
	movq %rdi, %rcx
	shrq $2, %rcx                   # %rcx = full 4-element block count
	movq %rdi, %r8
	andq $3, %r8                    # %r8 = n & 3 (tail element count)
	vpxor %ymm3, %ymm3, %ymm3       # carry vector = 0 in all lanes

	testq %rcx, %rcx
	je .Ltail

.Lvec_loop:
	vmovdqu (%rsi), %ymm0           # %ymm0 = [p, q | r, s]
	vpslldq $8, %ymm0, %ymm1        # per-lane shift left by 8 bytes: [0, p | 0, r]
	vpaddq %ymm1, %ymm0, %ymm0      # [p, p+q | r, r+s]
	vpermq $0x55, %ymm0, %ymm1      # broadcast qword1 (p+q) to all lanes
	vpaddq %ymm1, %ymm0, %ymm2      # high lane = [r+p+q, r+s+p+q]; low lane garbage
	vpblendd $0xF0, %ymm2, %ymm0, %ymm0
	                                # low lane from %ymm0, high lane from %ymm2:
	                                # %ymm0 = [p, p+q, p+q+r, p+q+r+s]
	vpaddq %ymm3, %ymm0, %ymm0      # add carry: [c+p, c+p+q, c+p+q+r, c+p+q+r+s]
	vmovdqu %ymm0, (%rdx)           # store the 4 prefix sums
	vpermq $0xFF, %ymm0, %ymm3      # broadcast qword3: new carry (already includes c)
	addq $32, %rsi
	addq $32, %rdx
	decq %rcx
	jnz .Lvec_loop

.Ltail:
	vzeroupper                      # legacy SSE state OK for the scalar tail
	vpextrq $0, %xmm3, %r10         # %r10 = scalar carry (0 if vector loop ran 0 times)
	testq %r8, %r8
	je .Ldone
.Ltail_loop:
	movq (%rsi), %rax
	addq %rax, %r10
	movq %r10, (%rdx)
	addq $8, %rsi
	addq $8, %rdx
	decq %r8
	jnz .Ltail_loop
.Ldone:
	ret
	.size prefix_sum, .-prefix_sum

# Notes: all loads/stores are unaligned 256-bit moves, so no alignment is
# assumed on a or out.  n >= 1 is handled for all sizes (n = 1 skips the
# vector loop, carry extract still yields 0 correctly).  No calls, no
# stack frame, no callee-saved registers (rax, rcx, rdx, rsi, rdi, r8,
# r10, ymm0-ymm3 are all call-clobbered).
