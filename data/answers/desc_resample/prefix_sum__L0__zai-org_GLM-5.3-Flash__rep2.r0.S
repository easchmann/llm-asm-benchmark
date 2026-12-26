# void prefix_sum(long n, const long *a, long *out)
#
# Computes the running (inclusive) prefix sum of a[] into out[].
# Vectorized with AVX2: processes 4 qwords per iteration using an
# in-register Hillis-Steele scan (two shuffle/blend/add steps), plus a
# carried total across chunks. Remaining n % 4 elements are handled
# with a scalar tail loop.
#
# System V AMD64: rdi = n, rsi = a, rdx = out.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # r8 = src pointer, r9 = dst pointer
    movq  %rsi, %r8
    movq  %rdx, %r9

    # ymm2 = zero vector (used for blending padding lanes)
    vpxor %ymm2, %ymm2, %ymm2

    # xmm3 = carry (running total before current chunk), starts at 0
    vpxor %xmm3, %xmm3, %xmm3

    # rcx = n / 4   (number of full 4-element chunks)
    # r11 = n & 3   (tail element count)
    movq  %rdi, %rcx
    shrq  $2, %rcx
    movl  %edi, %r11d
    andl  $3, %r11d

    # Skip vector loop if there are no full chunks
    jrcxz .Ltail

.Lvec_loop:
    # load chunk [a0, a1, a2, a3]
    vmovdqu (%r8), %ymm0

    # ---- scan step 1 (distance 1) ----
    # ymm1 = [a0, a0, a1, a2]
    vpermq $0x90, %ymm0, %ymm1
    # zero out qword 0 -> ymm1 = [0, a0, a1, a2]
    vpblendd $0x03, %ymm2, %ymm1, %ymm1
    # ymm0 = [a0, a0+a1, a1+a2, a2+a3]
    vpaddq %ymm1, %ymm0, %ymm0

    # ---- scan step 2 (distance 2) ----
    # ymm1 = [a0, a0, a0, a0+a1]
    vpermq $0x40, %ymm0, %ymm1
    # zero out qwords 0 and 1 -> ymm1 = [0, 0, a0, a0+a1]
    vpblendd $0x0F, %ymm2, %ymm1, %ymm1
    # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]  (inclusive scan of chunk)
    vpaddq %ymm1, %ymm0, %ymm0

    # ---- add running carry from previous chunks ----
    vpbroadcastq %xmm3, %ymm4
    vpaddq %ymm4, %ymm0, %ymm0

    # store prefix sums
    vmovdqu %ymm0, (%r9)

    # ---- update carry = chunk total + old carry = final element ----
    vextracti128 $1, %ymm0, %xmm5        # xmm5 = [s2, s3]
    vpshufd $0xEE, %xmm5, %xmm3          # xmm3 = [s3, s3] (low qword = new carry)

    addq $32, %r8
    addq $32, %r9
    decq %rcx
    jnz .Lvec_loop

.Ltail:
    testq %r11, %r11
    jz .Ldone

    # bring scalar carry over from xmm3
    vmovq %xmm3, %r10

.Ltail_loop:
    addq (%r8), %r10
    movq %r10, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %r11
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
