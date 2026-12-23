    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
.Lvnext:
    cmpq    $4, %rdx
    jl      .Ltail_check
    # ---- AVX2: 4 queries at once, branchless vector binary search ----
    vmovdqu (%rcx), %ymm0                 # keys[0..3]
    vpxor   %xmm1, %xmm1, %xmm1           # lo = 0
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2             # hi = n
    vpcmpeqd %ymm15, %ymm15, %ymm15       # constant -1 (== +1 when negated)
.Lvloop:
    vpcmpgtq %ymm1, %ymm2, %ymm5          # active = (hi > lo)
    vptest   %ymm5, %ymm5
    jz       .Lvstore                     # done when lo == hi on all lanes
    vmovdqa  %ymm5, %ymm9                 # save active mask (gather clobbers it)
    vpaddq   %ymm2, %ymm1, %ymm3
    vpsrlq   $1, %ymm3, %ymm3             # mid = (lo + hi) / 2
    vpgatherqq %ymm5, (%rsi,%ymm3,8), %ymm4   # sorted[mid], active lanes only
    vpsubq   %ymm15, %ymm3, %ymm8         # mid + 1
    vpcmpgtq %ymm4, %ymm0, %ymm7          # gt = (key > sorted[mid])
    vpandn   %ymm9, %ymm7, %ymm6          # left  = ~gt & active  -> hi = mid
    vpand    %ymm9, %ymm7, %ymm7          # right =  gt & active  -> lo = mid+1
    vpblendvb %ymm7, %ymm8, %ymm1, %ymm1
    vpblendvb %ymm6, %ymm3, %ymm2, %ymm2
    jmp      .Lvloop
.Lvstore:
    vmovdqu %ymm1, (%r8)                  # idx[0..3] = lo
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx
    jmp     .Lvnext

    # ---- scalar for the remaining 0..3 queries ----
.Ltail_check:
    testq   %rdx, %rdx
    jz      .Ldone
.Ltail_loop:
    movq    (%rcx), %rax                  # key
    xorl    %r9d, %r9d                    # lo = 0
    movq    %rdi, %r10                    # hi = n
.Lbs_loop:
    cmpq    %r10, %r9
    jge     .Lbs_done                     # while (lo < hi)
    leaq    (%r9,%r10), %r11
    shrq    $1, %r11                      # mid = (lo + hi) / 2
    cmpq    (%rsi,%r11,8), %rax           # key vs sorted[mid]
    jle     .Lbs_left                     # sorted[mid] >= key -> hi = mid
    leaq    1(%r11), %r9                  # else lo = mid + 1
    jmp     .Lbs_loop
.Lbs_left:
    movq    %r11, %r10
    jmp     .Lbs_loop
.Lbs_done:
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Ltail_loop
.Ldone:
    vzeroupper
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
