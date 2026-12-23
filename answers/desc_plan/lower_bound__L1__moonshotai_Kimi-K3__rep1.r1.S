    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Vectorized across queries: 4 queries per AVX2 group run their binary
# searches in lockstep, fetching sorted[mid] via vpgatherqq. Remaining
# q % 4 queries use an equivalent scalar binary search.
#
# Register use:
#   rdi  = n (constant)          ymm0 = 4 keys
#   rsi  = sorted base           ymm1 = lo vector
#   rdx  = keys_end              ymm2 = hi vector
#   rcx  = walking keys ptr      ymm3 = mid (gather indices)
#   r8   = walking idx ptr       ymm4 = gathered sorted[mid]
#   r9   = group counter / mid   ymm5 = active mask (hi > lo)
#   r10  = lo (scalar)           ymm6 = gather mask copy, then predicate
#   r11  = hi (scalar)           ymm7 = constant 1 per lane
#   rax  = key (scalar)          ymm8 = mid+1
#
# No callee-saved registers are touched and no calls are made.

lower_bound:
    mov     %rdx, %r9
    shr     $2, %r9                       # r9 = number of full groups of 4
    lea     (%rcx,%rdx,8), %rdx           # rdx = keys_end = keys + q
    test    %r9, %r9
    jz      .Ltail

    vpcmpeqd %ymm7, %ymm7, %ymm7          # all ones
    vpsrlq  $63, %ymm7, %ymm7             # ymm7 = [1,1,1,1]

.Lgroup:
    vmovdqu (%rcx), %ymm0                 # load 4 keys
    vpxor   %ymm1, %ymm1, %ymm1           # lo = 0
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2             # hi = n

.Lbin:
    vpcmpgtq %ymm1, %ymm2, %ymm5          # active = (hi > lo), signed
    vmovmskpd %ymm5, %eax
    test    %eax, %eax
    jz      .Lstore                       # all 4 lanes converged

    vpsubq  %ymm1, %ymm2, %ymm3           # hi - lo
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3           # mid = lo + (hi-lo)/2 (overflow-safe)
    vpaddq  %ymm7, %ymm3, %ymm8           # mid + 1 (independent of gather)

    vmovdqa %ymm5, %ymm6                  # gather mask (the gather zeroes it)
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm4   # sorted[mid]; masked lanes: no access

    vpcmpgtq %ymm4, %ymm0, %ymm6          # key > sorted[mid] <=> sorted[mid] < key
    vpand   %ymm5, %ymm6, %ymm6           # restrict updates to active lanes
    vpblendvb %ymm6, %ymm8, %ymm1, %ymm1  # lo = pred ? mid+1 : lo
    vpblendvb %ymm6, %ymm2, %ymm3, %ymm2  # hi = pred ? hi    : mid
    jmp     .Lbin

.Lstore:
    vmovdqu %ymm1, (%r8)                  # store 4 results
    add     $32, %rcx
    add     $32, %r8
    dec     %r9
    jnz     .Lgroup

.Ltail:
    vzeroupper
    cmp     %rdx, %rcx                    # any leftover queries (q % 4)?
    jae     .Ldone

.Lscalar:
    mov     (%rcx), %rax                  # key
    xor     %r10d, %r10d                  # lo = 0
    mov     %rdi, %r11                    # hi = n
.Lsloop:
    cmp     %r10, %r11                    # while (lo < hi)
    jbe     .Lsstore
    mov     %r11, %r9
    sub     %r10, %r9
    shr     $1, %r9
    add     %r10, %r9                     # mid = lo + (hi-lo)/2
    cmpq    (%rsi,%r9,8), %rax            # key - sorted[mid]
    jg      .Lslo                         # sorted[mid] < key -> go right
    mov     %r9, %r11                     # hi = mid
    jmp     .Lsloop
.Lslo:
    lea     1(%r9), %r10                  # lo = mid + 1
    jmp     .Lsloop
.Lsstore:
    mov     %r10, (%r8)
    add     $8, %rcx
    add     $8, %r8
    cmp     %rdx, %rcx
    jb      .Lscalar

.Ldone:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
