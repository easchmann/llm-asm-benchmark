# void prefix_sum(long n, const long *a, long *out)
# Computes running prefix sums: out[i] = a[0]+...+a[i].
#
# Register usage (System V AMD64):
#   %rdi = n, %rsi = a, %rdx = out (all caller-saved, freely clobbered)
#   %r8  = number of vector-loop elements (n & ~3)
#   %rcx = loop counters
#   %r9  = running scalar carry s
#   %ymm0 = working vector, %ymm2/%ymm3 = temporaries, %ymm6 = zero
#
# Vector core (AVX2): for each block of 4 quads
#   p = v + pslldq(v,8)          -> [a0, a0+a1, a2, a2+a3]       (per-128-lane)
#   p += blend(permbc(p,1))      -> [a0, a01, a012, a0123]       (block prefix)
#   block += broadcast(carry)    -> final prefix sums incl. carry
#   carry += element 3 (whole-block sum)

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xor     %r9d, %r9d              # s = 0
        mov     %rdi, %r8
        and     $-4, %r8                # elements handled by the vector loop
        jz      .Ltail

        vpxor   %ymm6, %ymm6, %ymm6     # zero vector for blends
        mov     %r8, %rcx
.Lvloop:
        vmovdqu (%rsi), %ymm0           # v = a[i..i+3]
        vpslldq $8, %ymm0, %ymm2        # per 128-bit lane: [0, low]
        vpaddq  %ymm0, %ymm2, %ymm0     # [a0, a0+a1, a2, a2+a3]
        vpermq  $0x55, %ymm0, %ymm2     # broadcast element 1 (a0+a1)
        vpblendd $0xF0, %ymm2, %ymm6, %ymm2 # [0, 0, a0+a1, a0+a1]
        vpaddq  %ymm2, %ymm0, %ymm0     # block prefix: [a0, a01, a012, a0123]
        vmovq   %r9, %xmm3
        vpbroadcastq %xmm3, %ymm3
        vpaddq  %ymm3, %ymm0, %ymm0     # add running carry s
        vmovdqu %ymm0, (%rdx)           # store out[i..i+3]
        vextracti128 $1, %ymm0, %xmm2
        vpextrq $1, %xmm2, %rax         # element 3 = total of block incl. carry
        add     %rax, %r9               # new carry s
        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rcx
        jnz     .Lvloop
        vzeroupper

.Ltail:                                 # handle n % 4 remaining elements
        mov     %rdi, %rcx
        and     $3, %rcx
        jz      .Ldone
.Lsloop:
        mov     (%rsi), %rax
        add     %rax, %r9
        mov     %r9, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %rcx
        jnz     .Lsloop
.Ldone:
        ret

        .size   prefix_sum, . - prefix_sum
        .section .note.GNU-stack,"",@progbits
