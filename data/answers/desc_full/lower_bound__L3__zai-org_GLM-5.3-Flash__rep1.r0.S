# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For every key, find the position of the first element of sorted that is
# not smaller than the key (or n if none) and store it in idx.
#
# Scalar per-key binary search, but four keys are searched simultaneously
# in the 64-bit lanes of one YMM register (AVX2).  A scalar loop handles
# the q % 4 remaining keys.
#
# Register usage:
#   rdi = n (copied to r10), rsi = sorted,
#   rdx = q, rcx = keys (advances), r8 = idx (advances),
#   r9  = group counter / scratch, r10 = n, rax, rbx, r11, r12 = scratch
#   ymm0 = lo, ymm1 = hi, ymm2 = keys, ymm3..ymm15 = temporaries
#
    .text
    .globl  lower_bound
    .p2align 4
lower_bound:
    push    %rbx
    push    %r12
    sub     $32, %rsp            # scratch area for the "gather by hand"

    mov     %rdi, %r10           # r10 = n (kept for the whole function)
    mov     %rdx, %rax
    shr     $2, %rax
    mov     %rax, %r9            # number of full 4-key groups
    and     $3, %rdx             # number of leftover keys for scalar loop

    test    %rax, %rax
    je      .Ltail

    movq    %r10, (%rsp)
    vbroadcastsd (%rsp), %ymm6     # ymm6 = { n, n, n, n }

.Lgroup_loop:
    vmovdqu   (%rcx), %ymm2       # ymm2 = keys[0..3]
    vpxor     %xmm0, %xmm0, %xmm0 # ymm0 = lo = 0 (all lanes)
    vmovdqa   %ymm6, %ymm1        # ymm1 = hi = n (all lanes)

.Lvsearch:
    # active = hi > lo (per lane)
    vpcmpgtq %ymm0, %ymm1, %ymm10
    vptest   %ymm10, %ymm10
    je       .Lvdone             # no active lanes left -> store results

    # mid = lo + ((hi - lo) >> 1)
    vpsubq   %ymm0, %ymm1, %ymm11
    vpsrlq   $1, %ymm11, %ymm11
    vpaddq   %ymm0, %ymm11, %ymm11
    # clamp inactive lanes to index 0 (safe) : midsafe = mid & active
    vpand    %ymm10, %ymm11, %ymm11

    # "gather": load sorted[midsafe[i]] into ymm12 via the stack scratch
    vmovdqu  %ymm11, (%rsp)
    mov      (%rsp), %rax
    mov      (%rsi,%rax,8), %rax
    mov      %rax, (%rsp)
    mov      8(%rsp), %rax
    mov      (%rsi,%rax,8), %rax
    mov      %rax, 8(%rsp)
    mov      16(%rsp), %rax
    mov      (%rsi,%rax,8), %rax
    mov      %rax, 16(%rsp)
    mov      24(%rsp), %rax
    mov      (%rsi,%rax,8), %rax
    mov      %rax, 24(%rsp)
    vmovdqu  (%rsp), %ymm12       # ymm12 = sorted[mid]

    # lt = key > sorted[mid]   (i.e. sorted[mid] < key)
    vpcmpgtq %ymm12, %ymm2, %ymm13

    # midinc = (midsafe + (active ? 1 : 0))  -> mid + 1 on active lanes
    vpsrlq   $63, %ymm10, %ymm15
    vpaddq   %ymm11, %ymm15, %ymm15

    # lo' = active ? (lt ? mid + 1 : lo) : lo
    vblendvpd %ymm13, %ymm15, %ymm0, %ymm14
    vblendvpd %ymm10, %ymm14, %ymm0, %ymm0
    # hi' = active ? (lt ? hi : mid) : hi
    vblendvpd %ymm13, %ymm1, %ymm11, %ymm14
    vblendvpd %ymm10, %ymm14, %ymm1, %ymm1

    jmp      .Lvsearch

.Lvdone:
    vmovdqu  %ymm0, (%r8)         # store lower bounds of 4 keys
    add      $32, %rcx
    add      $32, %r8
    dec      %r9
    jnz      .Lgroup_loop

.Ltail:
    test    %rdx, %rdx
    je      .Ldone
.Lkey_loop:
    mov     (%rcx), %r12          # key
    xor     %ebx, %ebx            # lo = 0
    mov     %r10, %r9             # hi = n
.Lsearch:
    cmp     %r9, %rbx             # lo >= hi ?
    jae     .Lfound
    lea     (%rbx,%r9), %r11
    shr     $1, %r11              # mid = (lo + hi) / 2
    cmp     %r12, (%rsi,%r11,8)   # sorted[mid] vs key
    jge     .Lup                  # sorted[mid] >= key -> hi = mid
    lea     1(%r11), %rbx         # lo = mid + 1
    jmp     .Lsearch
.Lup:
    mov     %r11, %r9
    jmp     .Lsearch
.Lfound:
    mov     %rbx, (%r8)
    add     $8, %rcx
    add     $8, %r8
    dec     %rdx
    jnz     .Lkey_loop

.Ldone:
    add     $32, %rsp
    pop     %r12
    pop     %rbx
    ret
