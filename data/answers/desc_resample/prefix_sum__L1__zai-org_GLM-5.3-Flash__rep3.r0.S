# void prefix_sum(long n, const long *a, long *out)
# Computes running prefix sums: out[i] = a[0] + ... + a[i].
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX2 for the main loop (4 int64 lanes per iteration) and a
# scalar loop for the tail elements (n mod 4).

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
    .align 16
prefix_sum:
    # %rdi = n        (>= 1)
    # %rsi = a
    # %rdx = out
    # %r8  = i (element index)
    # %r9  = running sum s
    # %rcx = last index eligible for the vector loop (n - 4)

    vpxor  %xmm0, %xmm0, %xmm0        # ymm0 = 0 (used as blend source)
    xor    %r8d, %r8d                 # i = 0
    xor    %r9d, %r9d                 # s = 0
    lea    -4(%rdi), %rcx             # rcx = n - 4
    cmp    %rcx, %r8
    jg     .Ltail                     # n < 4 -> skip vector loop

    # ---- vector loop: 4 elements per iteration ----
    # given x = [a0,a1,a2,a3] and carry s, produce
    # [s+a0, s+a0+a1, s+a0+a1+a2, s+a0+a1+a2+a3]
.Lvloop:
    vmovdqu (%rsi,%r8,8), %ymm1       # ymm1 = [a0,a1,a2,a3]

    # pairwise starts: [0, a0, 0, a2]
    vpermq  $0xA0, %ymm1, %ymm2       # [a0,a0,a2,a2]
    vpblendd $0xCC, %ymm2, %ymm0, %ymm2   # keep lanes 1,3 -> [0,a0,0,a2]
    vpaddq  %ymm2, %ymm1, %ymm3       # [a0, a0+a1, a2, a2+a3]

    # propagate low pair sum into high pair: [*,*,a0+a1,a0+a1]
    vpermq  $0x55, %ymm3, %ymm4       # broadcast lane1 = a0+a1
    vpblendd $0xF0, %ymm4, %ymm0, %ymm4   # keep lanes 2,3 -> [0,0,a0+a1,a0+a1]
    vpaddq  %ymm4, %ymm3, %ymm3       # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # add running carry s to every lane
    vmovq   %r9, %xmm5
    vpbroadcastq %xmm5, %ymm5
    vpaddq  %ymm5, %ymm3, %ymm3

    vmovdqu %ymm3, (%rdx,%r8,8)       # out[i..i+3]

    # s += a0 + a1 + a2 + a3  (lane 3 of ymm3, which already includes s)
    vextracti128 $1, %ymm3, %xmm4
    vpextrq $1, %xmm4, %r9

    add    $4, %r8
    cmp    %rcx, %r8
    jle    .Lvloop

.Ltail:
    cmp    %rdi, %r8
    jge    .Ldone

    # ---- scalar loop for remaining n mod 4 elements ----
.Lsloop:
    mov    (%rsi,%r8,8), %rax
    add    %rax, %r9
    mov    %r9, (%rdx,%r8,8)
    add    $1, %r8
    cmp    %rdi, %r8
    jl     .Lsloop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
