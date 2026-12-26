# prefix_sum(long n, const long *a, long *out)
# Computes running prefix sums; out[i] = a[0]+...+a[i].
#
# Strategy: AVX2 scan over blocks of 4 elements.
#   1. load block v = [a0,a1,a2,a3]
#   2. prefix within block via two permute-and-add steps (Hillis-Steele style):
#        v += shift_by_1(v)   (with lane 0 zeroed)
#        v += shift_by_2(v)   (with lanes 0,1 zeroed)
#   3. add carry (prefix sum of all previous blocks), store, extract new carry.
# Remainder (n % 4) handled with a scalar loop seeded with the carry.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    vpxor   %ymm7, %ymm7, %ymm7      # zero vector
    vpxor   %ymm4, %ymm4, %ymm4      # carry = 0, as broadcast lanes
    vmovdqa .Lidx1(%rip), %ymm5      # permute index: shift right by 1 qword
    vmovdqa .Lidx2(%rip), %ymm6      # permute index: shift right by 2 qwords
    cmp     $4, %rdi
    jl      .Ltail

.Lvec_loop:
    vmovdqu (%rsi), %ymm0            # v = [a0,a1,a2,a3]

    # step 1: v += shift1(v), shift1 has lane 0 replaced by zero
    vpermd  %ymm0, %ymm5, %ymm1      # [x, a0, a1, a2]
    vpblendd $0x03, %ymm7, %ymm1, %ymm1   # zeroes dwords 0..1 -> [0, a0, a1, a2]
    vpaddq  %ymm1, %ymm0, %ymm0      # [a0, a0+a1, a1+a2, a2+a3]

    # step 2: v += shift2(v), shift2 has lanes 0,1 replaced by zero
    vpermd  %ymm0, %ymm6, %ymm1      # [x, x, v0, v1]
    vpblendd $0x0F, %ymm7, %ymm1, %ymm1   # zeroes dwords 0..3 -> [0,0, a0, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0      # full in-block prefix

    # add running carry from previous blocks
    vpaddq  %ymm4, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    # new carry = last element, broadcast to all lanes
    vextracti128 $1, %ymm0, %xmm1
    vpshufd $0xFF, %xmm1, %xmm1      # replicate dword 3
    vpbroadcastq %xmm1, %ymm4

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .Lvec_loop

.Ltail:
    vmovq   %xmm4, %r8               # scalar carry (low qword of broadcast lanes)
.Ltail_loop:
    add     (%rsi), %r8
    mov     %r8, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rdi
    jnz     .Ltail_loop
    ret

    .section .rodata
    .align 32
.Lidx1:                              # dword indices for shift-by-1
    .long 0,0,0,1,2,3,4,5
.Lidx2:                              # dword indices for shift-by-2
    .long 0,0,0,0,0,1,2,3

    .section .note.GNU-stack,"",@progbits
