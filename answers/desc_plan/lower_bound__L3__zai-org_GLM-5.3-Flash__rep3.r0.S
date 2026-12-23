# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For every key, store in idx the index of the first element of sorted
# that is >= key, or n if there is none (half-open binary search, ties
# move hi down, so duplicates resolve to the first matching index).
#
# Key-based vectorization: 4 keys searched simultaneously in AVX2 ymm
# registers (each lane holds an independent (lo,hi) interval).  The
# q mod 4 leftover keys are handled by a scalar binary search.
#
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.

    .text
    .globl lower_bound
lower_bound:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15              # r15 = n
    movq    %rsi, %r13              # r13 = sorted base
    movq    %rdx, %r14              # r14 = remaining keys
    movq    %rcx, %rbx              # rbx = keys cursor
    movq    %r8,  %r12              # r12 = idx cursor

    # constants
    movl    $1, %eax
    vmovq   %rax, %xmm6
    vpbroadcastq %xmm6, %ymm6       # ymm6 = 1,1,1,1
    vpcmpeqd %ymm9, %ymm9, %ymm9    # ymm9 = all ones (inversion mask)

.Lvec_loop:
    cmpq    $4, %r14
    jl      .Ltail

    # ---- load 4 keys into ymm0 (lanes 0..3) ----
    vmovq   (%rbx), %xmm0
    vpinsrq $1, 8(%rbx), %xmm0, %xmm0
    vmovq   16(%rbx), %xmm8
    vpinsrq $1, 24(%rbx), %xmm8, %xmm8
    vinserti128 $1, %xmm8, %ymm0, %ymm0

    vpxor   %ymm1, %ymm1, %ymm1     # ymm1 = lo = 0
    vmovq   %r15, %xmm2
    vpbroadcastq %xmm2, %ymm2       # ymm2 = hi = n (all lanes)

.Linner:
    # done mask: lanes with lo == hi
    vpcmpeqq %ymm2, %ymm1, %ymm7
    vpmovmskb %ymm7, %eax
    cmpl    $-1, %eax
    je      .Lstore                 # all four lanes finished

    # mid = (lo + hi) >> 1   (both non-negative, so logical shift is exact)
    vpaddq  %ymm2, %ymm1, %ymm3
    vpsrlq  $1, %ymm3, %ymm3

    # extract the four mid lanes and clamp each to n-1 (a finished lane
    # can have lo == hi == n, which would read sorted[n] out of bounds;
    # its comparison is neutralized below, so the clamped load is unused)
    vpextrq $0, %xmm3, %rax
    vpextrq $1, %xmm3, %rdx
    vextracti128 $1, %ymm3, %xmm8
    vpextrq $0, %xmm8, %r9
    vpextrq $1, %xmm8, %r10
    leaq    -1(%r15), %r11          # n-1
    cmpq    %r15, %rax
    cmovae  %r11, %rax
    cmpq    %r15, %rdx
    cmovae  %r11, %rdx
    cmpq    %r15, %r9
    cmovae  %r11, %r9
    cmpq    %r15, %r10
    cmovae  %r11, %r10

    # load sorted[mid] for each lane
    vmovq   (%r13,%rax,8), %xmm4
    vpinsrq $1, (%r13,%rdx,8), %xmm4, %xmm4
    vmovq   (%r13,%r9,8), %xmm8
    vpinsrq $1, (%r13,%r10,8), %xmm8, %xmm8
    vinserti128 $1, %xmm8, %ymm4, %ymm4

    # cmp = (key > sorted[mid])  (signed; ties take the hi = mid branch)
    vpcmpgtq %ymm4, %ymm0, %ymm5
    # neutralize finished lanes: cmp &= (lo != hi)
    vpxor   %ymm9, %ymm7, %ymm7     # ymm7 = ~done = active
    vpand   %ymm7, %ymm5, %ymm5

    # update state
    vpaddq  %ymm6, %ymm3, %ymm7     # mid + 1
    vpblendvb %ymm5, %ymm7, %ymm1, %ymm1   # lo = cmp ? mid+1 : lo
    vpblendvb %ymm5, %ymm2, %ymm3, %ymm2   # hi = cmp ? hi : mid
    jmp     .Linner

.Lstore:
    # store the four answers (lo lanes of ymm1)
    vpextrq $0, %xmm1, %rax
    vpextrq $1, %xmm1, %rdx
    vextracti128 $1, %ymm1, %xmm8
    vpextrq $0, %xmm8, %r9
    vpextrq $1, %xmm8, %r10
    movq    %rax, (%r12)
    movq    %rdx, 8(%r12)
    movq    %r9, 16(%r12)
    movq    %r10, 24(%r12)

    addq    $32, %rbx
    addq    $32, %r12
    subq    $4, %r14
    jmp     .Lvec_loop

# ---- scalar tail: q mod 4 leftover keys ----
.Ltail:
    testq   %r14, %r14
    je      .Ldone

    movq    (%rbx), %rdi            # key
    xorl    %ebp, %ebp              # lo = 0
    movq    %r15, %rsi              # hi = n
.Lscalar_search:
    cmpq    %rsi, %rbp
    jge     .Lscalar_done           # lo >= hi -> answer is lo
    leaq    (%rbp,%rsi), %rax
    shrq    %rax                    # mid = (lo + hi) >> 1
    movq    (%r13,%rax,8), %rdx     # v = sorted[mid]
    cmpq    %rdx, %rdi              # key ? v  (signed)
    jle     .Lscalar_hi             # key <= v -> hi = mid
    leaq    1(%rax), %rbp           # v < key  -> lo = mid + 1
    jmp     .Lscalar_search
.Lscalar_hi:
    movq    %rax, %rsi
    jmp     .Lscalar_search
.Lscalar_done:
    movq    %rbp, (%r12)
    addq    $8, %rbx
    addq    $8, %r12
    subq    $1, %r14
    jmp     .Ltail

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
