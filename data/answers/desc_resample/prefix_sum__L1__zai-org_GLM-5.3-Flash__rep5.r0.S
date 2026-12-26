# void prefix_sum(long n, const long *a, long *out)
# GNU assembler (AT&T syntax), x86-64 System V, AVX2.
#
# Computes out[i] = a[0] + a[1] + ... + a[i] for i = 0..n-1.
#
# Strategy:
#   - Main loop processes 4 elements (one ymm register of qwords) per iteration.
#     An in-block prefix sum is computed with two shift-and-add steps
#     (shift amounts of 1 and 2 qwords), where out-of-range lanes are forced
#     to zero via vpblendd against a zero register. A broadcast "carry"
#     register holding the running total from all previous blocks is then
#     added to every lane, and updated from the last lane of the result.
#   - Remaining 1..3 elements are handled by a scalar tail loop, seeded with
#     the running total extracted from the carry register.
#   - Loads/stores are unaligned (vmovdqu), so no alignment assumptions.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     rcx, rdi              # rcx = remaining element count
    vpxor   ymm3, ymm3, ymm3      # ymm3 = zero (for blending)
    vpxor   ymm2, ymm2, ymm2      # ymm2 = carry (running total, broadcast), starts at 0

.Lvec_loop:
    cmp     rcx, 4
    jl      .Ltail

    # Load 4 qwords: ymm0 = [a0, a1, a2, a3]
    vmovdqu ymm0, [rsi]

    # --- In-block prefix sum, step 1: add value shifted right by 1 qword ---
    # ymm1 = [x, a0, a1, a2]   (vpermq indices: 0,0,1,2)
    vpermq  ymm1, ymm0, 0x90
    vpblendd ymm1, ymm1, ymm3, 0x03   # force lane 0 (dwords 0,1) to zero:
                                      # ymm1 = [0, a0, a1, a2]
    vpaddq  ymm4, ymm0, ymm1          # t1 = [a0, a0+a1, a1+a2, a2+a3]

    # --- In-block prefix sum, step 2: add value shifted right by 2 qwords ---
    # ymm1 = [x, x, t1_0, t1_1] (vpermq indices: 0,0,0,1)
    vpermq  ymm1, ymm4, 0x40
    vpblendd ymm1, ymm1, ymm3, 0x0F   # zero lanes 0..3 (qwords 0,1):
                                      # ymm1 = [0, 0, t1_0, t1_1]
    vpaddq  ymm4, ymm4, ymm1          # t2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # --- Add carry from all previous blocks ---
    vpaddq  ymm4, ymm4, ymm2          # out-block = in-block prefix + carry
    vmovdqu [rdx], ymm4

    # --- Update carry: broadcast the last lane (total including this block) ---
    vpermq  ymm2, ymm4, 0xFF          # ymm2 = [t, t, t, t] with t = new total

    add     rsi, 32
    add     rdx, 32
    sub     rcx, 4
    jmp     .Lvec_loop

.Ltail:
    test    rcx, rcx
    jz      .Ldone

    # Extract running total (carry) into r8 for scalar tail processing.
    vextracti128 xmm0, ymm2, 0
    vmovq   r8, xmm0

.Ltail_loop:
    mov     rax, [rsi]            # rax = a[i]
    add     r8, rax               # s += a[i]
    mov     [rdx], r8             # out[i] = s
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
