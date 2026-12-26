# prefix_sum(long n, const long *a, long *out)
# System V ABI: %rdi = n (>= 1), %rsi = a, %rdx = out
# Computes out[i] = a[0] + a[1] + ... + a[i]  for 0 <= i < n.
#
# AVX2 implementation: blocks of 4 int64 lanes are inclusively scanned with a
# two-step Kogge-Stone permutation/add network; %r8 carries the running total
# of all previous blocks; a scalar loop handles the last n & 3 elements.
#
# Note: vpblendd blends at 32-bit dword granularity. To zero a whole 64-bit
# qword lane, BOTH dwords of that lane must be masked out. Therefore:
#   - zeroing qword lane 0   -> imm 0x03 (dwords 0,1)
#   - zeroing qword lanes 0..1 -> imm 0x0F (dwords 0..3)

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        # %rdi = n (>= 1), %rsi = a, %rdx = out
        vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = zero (for blends)
        xorl    %r8d, %r8d              # r8 = carry = 0 (sum of previous blocks)
        movq    %rdi, %rcx              # rcx = n
        andl    $3, %edi                # edi = n & 3  (tail element count)
        shrq    $2, %rcx                # rcx = number of full 4-lane blocks
        je      .Ltail                  # no full blocks -> scalar only

.Lvec_loop:
        # load block [a4k .. a4k+3]
        vmovdqu (%rsi), %ymm0

        # --- local scan step 1: shift by one lane ---
        vpermq  $0x90, %ymm0, %ymm1     # (e0,e0,e1,e2) = (a0, a0, a1, a2)
        vpblendd $0x03, %ymm3, %ymm1, %ymm1
                                        # zero qword lane 0 -> (0, a0, a1, a2)
        vpaddq  %ymm1, %ymm0, %ymm0     # (a0, a0+a1, a1+a2, a2+a3)

        # --- local scan step 2: shift by two lanes ---
        vpermq  $0x40, %ymm0, %ymm1     # (e0,e0,e0,e1) = (a0, a0, a0, a0+a1)
        vpblendd $0x0F, %ymm3, %ymm1, %ymm1
                                        # zero qword lanes 0-1 -> (0, 0, a0, a0+a1)
        vpaddq  %ymm1, %ymm0, %ymm0     # (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)

        # --- inject running carry from previous blocks ---
        vmovq   %r8, %xmm1              # carry into xmm
        vpbroadcastq %xmm1, %ymm1       # broadcast to all 4 lanes
        vpaddq  %ymm1, %ymm0, %ymm0     # lane j = sum of a[0..4k+j] = out[4k+j]

        # store out[4k .. 4k+3]
        vmovdqu %ymm0, (%rdx)

        # --- update carry with lane 3 of the block result ---
        vextracti128 $1, %ymm0, %xmm2   # xmm2 = (lane2, lane3)
        vpextrq $1, %xmm2, %r8          # r8 = lane 3 = total through 4k+3

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rcx
        jne     .Lvec_loop

.Ltail:
        # handle remaining 0..3 elements with the scalar carry
        testl   %edi, %edi
        je      .Ldone
.Ltail_loop:
        movq    (%rsi), %rax
        addq    %r8, %rax               # new prefix sum
        movq    %rax, (%rdx)
        movq    %rax, %r8               # becomes the carry for the next element
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
