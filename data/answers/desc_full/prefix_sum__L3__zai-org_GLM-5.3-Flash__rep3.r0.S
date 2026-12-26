# void prefix_sum(long n, const long *a, long *out)
# GNU assembler (AT&T syntax), x86-64 System V, no AVX-512.
#
# Strategy:
#   - Process 4 elements (one YMM vector) per iteration.
#   - Within a vector, compute lane-local prefix sums using two whole-register
#     byte shifts (vpslldq). vpslldq on a YMM register works on all 256 bits
#     and shifts in zeros, which is exactly what we need:
#       x                    = [x0,      x1,          x2,        x3        ]
#       x + shift(x,8)       = [x0,      x0+x1,       x1+x2,     x2+x3     ]
#       (..) + shift(..,16)  = [x0,      x0+x1,       x0+x1+x2,  x0+..+x3  ]
#   - A scalar running carry (sum of all previous elements) is broadcast to
#     all lanes and added, then updated with the lane-3 value (the total of
#     the vector).
#   - Remaining <= 3 elements are finished with a scalar loop.
#   - All memory accesses are unaligned-safe (vmovdqu), since a and out are
#     separately allocated and we cannot assume either alignment.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    lea    -4(%rdi), %r9            # r9 = n - 4 (last valid vector start)
    xor    %ecx, %ecx               # rcx = element index i = 0
    xor    %r8d, %r8d               # r8 = running carry (sum of previous elems)

    cmp    %r9, %rcx                # i <= n-4 ?
    jg     .Ltail

.Lloop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # x = a[i..i+3]

    vpslldq $8, %ymm0, %ymm1        # [ 0,  x0,  x1,  x2]
    vpaddq  %ymm1, %ymm0, %ymm1     # [x0, x0+x1, x1+x2, x2+x3]

    vpslldq $16, %ymm1, %ymm3       # [ 0,   0,  s0,  s1]
    vpaddq  %ymm3, %ymm1, %ymm1     # [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    vmovq   %r8, %xmm2              # carry -> xmm
    vpbroadcastq %xmm2, %ymm2       # broadcast carry to all lanes
    vpaddq  %ymm2, %ymm1, %ymm1     # add running carry to every lane

    vmovdqu %ymm1, (%rdx,%rcx,8)    # store out[i..i+3]

    # carry += total sum of this vector (= final lane value before carry add:
    # we recompute it as lane3 minus carry, or equivalently extract lane3 and
    # subtract; simplest: extract lane3 of the result and subtract carry)
    vextracti128 $1, %ymm1, %xmm3
    vpextrq $1, %xmm3, %rax         # rax = carry + total
    sub    %r8, %rax                # rax = total of this vector
    add    %rax, %r8                # carry = carry + total

    add    $4, %rcx
    cmp    %r9, %rcx
    jle    .Lloop

.Ltail:
    cmp    %rdi, %rcx               # i < n ?
    jge    .Ldone
    mov    (%rsi,%rcx,8), %rax
    add    %r8, %rax
    mov    %rax, (%rdx,%rcx,8)
    mov    %rax, %r8                # carry += a[i]
    inc    %rcx
    jmp    .Ltail

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
