/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, finds the first position in sorted whose element is >= key
 * (or n if none) and stores it in idx.  Four keys are searched in parallel
 * with AVX2 (vpgatherqq); the remainder is handled by a branchless scalar
 * binary search.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    testq   %rdx, %rdx
    jle     .Lret                       # q <= 0: nothing to do (q >= 1 per spec)

    pushq   %rbx
    cmpq    $4, %rdx
    jb      .Ltail                      # fewer than 4 keys: scalar path only

    /* ---- constants for the AVX2 4-way search ---- */
    vpxor   %ymm12, %ymm12, %ymm12      # all zeroes
    vpcmpeqd %ymm11, %ymm11, %ymm11
    vpsrlq  $63, %ymm11, %ymm11         # 1 in every qword
    vmovq   %rdi, %xmm10
    vpbroadcastq %xmm10, %ymm10         # n in every qword

.Lgroup:
    vmovdqu (%rcx), %ymm2               # 4 keys
    vpxor   %ymm0, %ymm0, %ymm0         # lo  = 0
    vmovdqa %ymm10, %ymm1               # len = n   (answer lies in [lo, lo+len))

    .p2align 4
.Lsearch:
    vpsrlq  $1, %ymm1, %ymm3            # half = len >> 1
    vpaddq  %ymm3, %ymm0, %ymm4         # mid  = lo + half
    vpcmpgtq %ymm12, %ymm1, %ymm6       # active = (len > 0)
    vmovdqa %ymm6, %ymm13               # gather destroys its mask operand
    vpgatherqq %ymm6, (%rsi,%ymm4,8), %ymm5   # val = sorted[mid] (active lanes)
    vpcmpgtq %ymm5, %ymm2, %ymm7        # (key > val)  ==  (val < key)
    vpand   %ymm13, %ymm7, %ymm7        # cond = (val < key) && active
    vpaddq  %ymm11, %ymm4, %ymm8        # mid + 1
    vpblendvb %ymm7, %ymm8, %ymm0, %ymm0    # lo  = cond ? mid+1        : lo
    vpsubq  %ymm3, %ymm1, %ymm9
    vpsubq  %ymm11, %ymm9, %ymm9        # len - half - 1
    vpblendvb %ymm7, %ymm9, %ymm3, %ymm1    # len = cond ? len-half-1 : half
    vpcmpgtq %ymm12, %ymm1, %ymm6       # any lane still active?
    vmovmskpd %ymm6, %eax
    testl   %eax, %eax
    jne     .Lsearch

    vmovdqu %ymm0, (%r8)                # store 4 results
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lgroup

.Ltail:                                 # 0..3 remaining keys, scalar search
    testq   %rdx, %rdx
    je      .Lfin
    .p2align 4
.Ltkey:
    movq    (%rcx), %r10                # key
    xorl    %eax, %eax                  # lo = 0
    movq    %rdi, %r11                  # hi = n
.Ltbs:
    cmpq    %rax, %r11
    jle     .Ltst                       # while (lo < hi)
    movq    %r11, %r9
    subq    %rax, %r9                   # hi - lo
    shrq    %r9                         # (hi - lo)/2
    addq    %rax, %r9                   # mid (overflow-free)
    leaq    1(%r9), %rbx                # mid + 1
    cmpq    %r10, (%rsi,%r9,8)          # sorted[mid] vs key
    cmovlq  %rbx, %rax                  # sorted[mid] <  key -> lo = mid + 1
    cmovgeq %r9, %r11                   # sorted[mid] >= key -> hi = mid
    jmp     .Ltbs
.Ltst:
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Ltkey

.Lfin:
    vzeroupper
    popq    %rbx
.Lret:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
