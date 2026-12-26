# void prefix_sum(long n, const long *a, long *out)
# x86-64 Linux, SysV, GNU/AT&T syntax.
# Arguments: n = rdi, a = rsi, out = rdx
#
# processes 4 elements per AVX2 iteration with an in-register Hillis-Steele
# scan plus a broadcast carry; remaining 0..3 elements are done scalar.

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # r10 = n & ~3  -> number of elements processed with vectors (multiple of 4)
    mov     r10, rdi
    and     r10, -4

    # r11 = a + (n & ~3)*8 -> end pointer of the vector part
    mov     r11, rsi
    lea     r11, [rsi + r10*8]

    # rcx = n & 3 -> scalar tail count (0..3)
    mov     rcx, rdi
    and     rcx, 3

    # ymm2 = carry broadcast (all lanes equal), starts at 0
    # ymm3 = all-zero source register for the blends
    vpxor   xmm2, xmm2, xmm2
    vpxor   xmm3, xmm3, xmm3

    # vector loop: while rsi < r11
    cmp     rsi, r11
    jae     .Ltail

.Lvec_loop:
    # load 4 qwords: ymm0 = [a0, a1, a2, a3]
    vmovdqu ymm0, [rsi]

    # --- in-block scan, step 1 (shift up by one lane, zero-fill lane 0) ---
    # r1 = [*, a0, a1, a2]  (imm8 0x93 = perms 3,0,1,2; lane 0 don't care)
    vpermq  ymm1, ymm0, 0x93
    # zero lane 0 of r1 (two dwords)
    vpblendd ymm1, ymm1, ymm3, 0x03
    # s = v + r1 = [a0, a0+a1, a1+a2, a2+a3]
    vpaddq  ymm0, ymm0, ymm1

    # --- in-block scan, step 2 (shift up by two lanes, zero-fill lanes 0/1) ---
    # r2 = [*, *, s0, s1]  (imm8 0x4E = perms 2,3,0,1; lanes 0/1 don't care)
    vpermq  ymm1, ymm0, 0x4E
    # zero lanes 0 and 1 of r2 (four dwords)
    vpblendd ymm1, ymm1, ymm3, 0x0F
    # t = s + r2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vpaddq  ymm0, ymm0, ymm1

    # --- add the running carry to every lane and store ---
    vpaddq  ymm0, ymm0, ymm2
    vmovdqu [rdx], ymm0

    # new carry = lane 3 of the stored result, broadcast into all lanes
    # lane3 = a0+a1+a2+a3 + old_carry
    vpermq  ymm2, ymm0, 0xFF

    add     rsi, 32
    add     rdx, 32
    cmp     rsi, r11
    jb      .Lvec_loop

.Ltail:
    # scalar carry = lane 0 of the carry broadcast
    vextracti128 xmm4, ymm2, 0
    vmovq   rax, xmm4

    # scalar tail: rax carries the running total, r8 is temporary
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
