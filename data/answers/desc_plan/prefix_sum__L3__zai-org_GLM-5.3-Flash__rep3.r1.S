# void prefix_sum(long n, const long *a, long *out)
# x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
# Arguments on entry: n = rdi, a = rsi, out = rdx.
#
# Strategy: process 4 elements per AVX2 iteration using an in-register
# Hillis-Steele scan (two lane-shift/add steps) plus a broadcast running
# carry (ymm2); the remaining 0..3 elements are handled by a scalar loop.

    .text
    .code64
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # r10 = n & ~3  -> number of elements processed by vectors (multiple of 4)
    mov     r10, rdi
    and     r10, -4

    # r11 = a + (n & ~3) * 8 -> end pointer (byte address) of the vector part
    lea     r11, [rsi + r10*8]

    # rcx = n & 3 -> scalar tail element count (0..3)
    mov     rcx, rdi
    and     rcx, 3

    # ymm2 = carry broadcast (all 4 lanes equal), starts at 0
    # ymm3 = all-zero source used by the blends
    vpxor   xmm2, xmm2, xmm2
    vpxor   xmm3, xmm3, xmm3

    # vector loop: while rsi < r11 (unsigned compare on addresses)
    cmp     rsi, r11
    jae     .Ltail

.Lvec_loop:
    # ymm0 = [a0, a1, a2, a3]   (lane 0 = lowest address)
    vmovdqu ymm0, [rsi]

    # --- in-block scan, step 1: shift up by one lane, zero-fill lane 0 ---
    # ymm1 = [*, a0, a1, a2]   (imm 0x93 = dest qword j <- src qword j-1)
    vpermq  ymm1, ymm0, 0x93
    # zero lane 0 of ymm1 (two dwords)
    vpblendd ymm1, ymm1, ymm3, 0x03
    # ymm0 = [a0, a0+a1, a1+a2, a2+a3]
    vpaddq  ymm0, ymm0, ymm1

    # --- in-block scan, step 2: shift up by two lanes, zero-fill lanes 0/1 ---
    # ymm1 = [*, *, s0, s1]    (imm 0x4E = dest qwords 2,3 <- src qwords 0,1)
    vpermq  ymm1, ymm0, 0x4E
    # zero lanes 0 and 1 of ymm1 (four dwords)
    vpblendd ymm1, ymm1, ymm3, 0x0F
    # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vpaddq  ymm0, ymm0, ymm1

    # add the running carry to every lane and store the block
    vpaddq  ymm0, ymm0, ymm2
    vmovdqu [rdx], ymm0

    # update carry broadcast: all lanes = lane 3 of result
    # lane3 = a0+a1+a2+a3 + old_carry = new running total
    vpermq  ymm2, ymm0, 0xFF

    add     rsi, 32
    add     rdx, 32
    cmp     rsi, r11
    jb      .Lvec_loop

.Ltail:
    # scalar carry = low qword of the carry broadcast
    vextracti128 xmm4, ymm2, 0
    vmovq   rax, xmm4

    # scalar tail: out[k] = carry + a[k]; the stored value is also the new carry
    test    rcx, rcx
    jz      .Ldone
.Ltail_loop:
    mov     r8, [rsi]
    add     rax, r8
    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
