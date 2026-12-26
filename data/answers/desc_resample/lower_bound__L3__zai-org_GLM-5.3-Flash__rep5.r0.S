# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For every key k in keys[0..q-1], find the index of the first element of
# sorted[] that is >= k (or n if none) and store it into idx[].
#
# Strategy:
#   - Process 4 keys at a time with AVX2, running a shared step-count binary
#     search: every lane keeps its own (lo, len) half-open search interval
#     [lo, lo+len) and performs the same number of branchless steps.
#   - The remaining q % 4 keys are handled with a scalar binary search.
#
# Invariants per lane (active = len > 0):
#   answer ∈ [lo, lo+len)
#   step:  half = len>>1 ; mid = lo+half
#          if sorted[mid] < key : lo = mid+1, len = len-half-1
#          else                 : len = half
#   When len becomes 0, lo is the answer; finished lanes are pinned at
#   len = 0 by feeding them a comparison value of INT64_MAX (never < key),
#   so they keep executing harmlessly while other lanes still run.
#
# Register usage (System V args): rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
#   rbx = n (callee-saved, pushed)
#   r9  = key-batch countdown / tail countdown
#   r10 = scalar lo, r11 = scalar len, rax/rdx = scalar temporaries
#   ymm0 key v, ymm1 lo v, ymm2 len v, ymm3 half v, ymm4 mid v,
#   ymm5 gathered values, ymm6 cmp mask, ymm7 gather mask (len != 0)
#   ymm8 = 0, ymm9 = all ones, ymm10 = 1, ymm11 = INT64_MAX,
#   ymm12..ymm14 = temporaries, xmm15 = shuffle scratch

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    push    %rbx
    mov     %rdi, %rbx                  # rbx = n

    mov     %rdx, %r9
    shr     $2, %r9                     # r9 = number of 4-key batches

    # --- constants -------------------------------------------------------
    vpxor   %ymm8, %ymm8, %ymm8         # ymm8  = 0
    vpcmpeqq %ymm8, %ymm8, %ymm9       # ymm9  = all ones
    mov     $1, %eax
    vmovq   %rax, %xmm15
    vpbroadcastq %xmm15, %ymm10        # ymm10 = 1 per qword lane
    vpsrlq  $1, %ymm9, %ymm11          # ymm11 = INT64_MAX per qword lane

    test    %r9, %r9
    jz      .Ltail

    # ============================================================
    #  Vector loop: 4 keys per iteration, branchless binary search
    # ============================================================
.Lvloop:
    vmovdqu (%rcx), %ymm0              # ymm0 = keys[i..i+3]
    vpxor   %ymm1, %ymm1, %ymm1        # ymm1 = lo = 0
    vmovq   %rbx, %xmm15
    vpbroadcastq %xmm15, %ymm2         # ymm2 = len = n

.Lvs:
    vpcmpeqq %ymm8, %ymm2, %ymm14      # ymm14 = (len == 0) mask
    vpandn  %ymm9, %ymm14, %ymm7       # ymm7  = (len != 0) gather mask
    vpsrlq  $1, %ymm2, %ymm3           # ymm3  = half = len >> 1
    vpaddq  %ymm3, %ymm1, %ymm4        # ymm4  = mid = lo + half
    vmovdqa %ymm11, %ymm5              # masked-out lanes read INT64_MAX
    vpgatherqq %ymm7, (%rsi,%ymm4,8), %ymm5   # ymm5 = sorted[mid] (masked)
    vpcmpgtq %ymm5, %ymm0, %ymm6       # ymm6  = sorted[mid] < key

    vpaddq  %ymm3, %ymm10, %ymm12      # half + 1
    vpand   %ymm6, %ymm12, %ymm12      # (half+1) on taken lanes
    vpaddq  %ymm12, %ymm1, %ymm1       # lo = mid+1 on taken lanes

    vpsubq  %ymm3, %ymm2, %ymm13       # len - half
    vpsubq  %ymm10, %ymm13, %ymm13     # len - half - 1
    vpand   %ymm6, %ymm13, %ymm13      # taken lanes
    vpandn  %ymm3, %ymm6, %ymm14       # half on untaken lanes
    vpaddq  %ymm13, %ymm14, %ymm2      # len = taken ? len-half-1 : half

    vptest  %ymm2, %ymm2
    jne     .Lvs                       # continue while any lane has len > 0

    vmovdqu %ymm1, (%r8)               # store the 4 answers
    add     $32, %rcx
    add     $32, %r8
    dec     %r9
    jnz     .Lvloop

    # ============================================================
    #  Scalar tail: remaining q % 4 keys
    # ============================================================
.Ltail:
    mov     %rdx, %r9
    and     $3, %r9
    jz      .Ldone

.Lkloop:
    mov     (%rcx), %rdi               # rdi = key
    xor     %r10d, %r10d               # r10 = lo = 0
    mov     %rbx, %r11                 # r11 = len = n

.Lss:
    mov     %r11, %rax
    shr     $1, %rax                   # rax = half
    lea     (%r10,%rax), %rdx          # rdx = mid = lo + half
    cmp     %rdi, (%rsi,%rdx,8)        # compare sorted[mid] with key
    jge     .Lselse                    # sorted[mid] >= key -> go left
    lea     1(%rdx), %r10              # lo = mid + 1
    sub     %rax, %r11                 # len -= half
    dec     %r11                       # len -= 1
    jz      .Lsstore
    jmp     .Lss
.Lselse:
    mov     %rax, %r11                 # len = half
    test    %r11, %r11
    jnz     .Lss

.Lsstore:
    mov     %r10, (%r8)                # idx[i] = lo
    add     $8, %rcx
    add     $8, %r8
    dec     %r9
    jnz     .Lkloop

.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size   lower_bound, . - lower_bound
