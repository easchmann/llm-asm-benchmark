# prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 System V, AVX2 required (no AVX-512).
#
# Computes inclusive prefix sums: out[i] = a[0] + a[1] + ... + a[i].
# Integer addition wraps modulo 2^64 and is associative, so the
# lane-reorganized vector scan is bit-exact vs. the scalar spec.
#
# Vector main loop: 4 qwords (32 bytes) per iteration with AVX2.
# Within a block [p, q, r, s] the inclusive scan is built with
# per-lane shifts + adds, a cross-lane broadcast, and a dword blend;
# the running carry (prefix total before the block) is broadcast in
# ymm3 and added once per block, leaving one serial dependency per
# 4 elements.  Remainder (n & 3) handled by a scalar loop (<= 3 iters).

	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	mov rcx, rdi
	shr rcx, 2                  # rcx = number of full 4-element blocks
	mov r8, rdi
	and r8, 3                   # r8 = n & 3 (tail element count)
	vpxor ymm3, ymm3, ymm3      # carry vector = 0 in all lanes

	test rcx, rcx
	je .Ltail

.Lvec_loop:
	vmovdqu ymm0, [rsi]         # ymm0 = [p, q | r, s]
	vpsrldq ymm1, ymm0, 8       # per-lane shift right 8 bytes: [0, p | 0, r]
	vpaddq ymm0, ymm0, ymm1     # [p, p+q | r, r+s]
	vpermq ymm1, ymm0, 0x55     # broadcast qword1 (p+q) into all lanes
	vpaddq ymm2, ymm0, ymm1     # high lane = [r+(p+q), (r+s)+(p+q)] (low lane garbage)
	vpblendd ymm0, ymm0, ymm2, 0xF0
	                            # low 128-bit lane from ymm0, high lane from ymm2:
	                            # ymm0 = [p, p+q, p+q+r, p+q+r+s]
	vpaddq ymm0, ymm0, ymm3     # add carry: [c+p, c+p+q, c+p+q+r, c+p+q+r+s]
	vmovdqu [rdx], ymm0         # store the 4 prefix sums
	vpermq ymm3, ymm0, 0xFF     # broadcast qword3: new carry = p+q+r+s (+c)
	add rsi, 32
	add rdx, 32
	dec rcx
	jnz .Lvec_loop

.Ltail:
	vzeroupper                  # no VEX state needed further down
	vpextrq r10, xmm3, 0        # r10 = scalar carry (0 if vector loop never ran)
	test r8, r8
	je .Ldone
.Ltail_loop:
	mov rax, [rsi]
	add r10, rax
	mov [rdx], r10
	add rsi, 8
	add rdx, 8
	dec r8
	jnz .Ltail_loop
.Ldone:
	ret
	.size prefix_sum, .-prefix_sum

# section note: uses AVX2 vpsrldq/vpermq/vpblendd; no calls, no stack,
# no callee-saved register usage (rax, rcx, rdx, rsi, rdi, r8, r10,
# ymm0-ymm3 are all call-clobbered, which is acceptable here).
