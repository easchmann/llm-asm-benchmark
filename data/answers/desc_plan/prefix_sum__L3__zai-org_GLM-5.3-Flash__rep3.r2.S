# void prefix_sum(long n, const long *a, long *out)
# x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
# Arguments on entry: n = %rdi, a = %rsi, out = %rdx.
#
# Strategy: process 4 elements per AVX2 iteration using an in-register
# Hillis-Steele scan (two lane-shift/add steps) plus a broadcast running
# carry (%ymm2); the remaining 0..3 elements are handled by a scalar loop.

    .text
    .code64
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # %r10 = n & ~3  -> number of elements processed by vectors (multiple of 4)
    movq    %rdi, %r10
    andq    $-4, %r10

    # %r11 = a + (n & ~3) * 8 -> end pointer (byte address) of the vector part
    leaq    (%rsi,%r10,8), %r11

    # %rcx = n & 3 -> scalar tail element count (0..3)
    movq    %rdi, %rcx
    andq    $3, %rcx

    # %ymm2 = carry broadcast (all 4 lanes equal), starts at 0
    # %ymm3 = all-zero source used by the blends
    vpxor   %xmm2, %xmm2, %xmm2
    vpxor   %xmm3, %xmm3, %xmm3

    # vector loop: while %rsi < %r11 (unsigned compare on addresses)
    cmpq    %r11, %rsi
    jae     .Ltail

.Lvec_loop:
    # %ymm0 = [a0, a1, a2, a3]   (lane 0 = lowest address)
    vmovdqu (%rsi), %ymm0

    # --- in-block scan, step 1: shift up by one lane, zero-fill lane 0 ---
    # %ymm1 = [*, a0, a1, a2]   (imm 0x93 = dest qword j <- src qword j-1)
    vpermq  $0x93, %ymm0, %ymm1
    # zero lane 0 of %ymm1 (two dwords)
    vpblendd $0x03, %ymm3, %ymm1, %ymm1
    # %ymm0 = [a0, a0+a1, a1+a2, a2+a3]
    vpaddq  %ymm1, %ymm0, %ymm0

    # --- in-block scan, step 2: shift up by two lanes, zero-fill lanes 0/1 ---
    # %ymm1 = [*, *, s0, s1]    (imm 0x40 = dest qword 2 <- src 0, dest qword 3 <- src 1)
    vpermq  $0x40, %ymm0, %ymm1
    # zero lanes 0 and 1 of %ymm1 (four dwords)
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1
    # %ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    vpaddq  %ymm1, %ymm0, %ymm0

    # add the running carry to every lane and store the block
    vpaddq  %ymm2, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    # update carry broadcast: all lanes = lane 3 of result
    # lane3 = a0+a1+a2+a3 + old_carry = new running total
    vpermq  $0xFF, %ymm0, %ymm2

    addq    $32, %rsi
    addq    $32, %rdx
    cmpq    %r11, %rsi
    jb      .Lvec_loop

.Ltail:
    # scalar carry = low qword of the carry broadcast
    vextracti128 $0, %ymm2, %xmm4
    vmovq   %xmm4, %rax

    # scalar tail: out[k] = carry + a[k]; the stored value is also the new carry
    testq   %rcx, %rcx
    jz      .Ldone
.Ltail_loop:
    movq    (%rsi), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
