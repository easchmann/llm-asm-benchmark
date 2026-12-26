# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V AMD64 arguments:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Strategy: q independent binary searches.  Main path processes keys
# four at a time with AVX2 (one search per qword lane, vpgatherqq for
# sorted[mid]).  Remaining q % 4 keys (and everything when q < 4) use
# a branchless scalar search.  Leaf function: no calls, no locals,
# only rbx and r12 are saved.
#
# Register use:
#   r9  = t (element index)              r10 = q & -4, then scratch
#   r11 = scalar key                     rbx = scalar lo
#   r12 = scalar hi                      rax = scalar mid / constant scratch
#
#   ymm0  = 4 keys            ymm1 = lo lanes       ymm2 = hi lanes
#   ymm3  = mid / gather idx  ymm4 = gather dest    ymm5 = active mask
#   ymm6  = gather mask copy  ymm7 = lt mask        ymm8 = ge mask
#   ymm9  = mid+1             ymm12 = 1 bcast       ymm13 = LONG_MAX bcast
#   ymm14 = n bcast           ymm15 = all ones

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12

    xorl    %r9d, %r9d              # t = 0
    movq    %rdx, %r10
    andq    $-4, %r10               # q4 = number of keys handled by vector loop
    je      .Ltail_test             # q < 4: scalar tail does all the work

    # ---------- vector constants ----------
    movabsq $1, %rax
    vmovq   %rax, %xmm12
    vpbroadcastq %xmm12, %ymm12     # 1 in every lane
    movabsq $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm13
    vpbroadcastq %xmm13, %ymm13     # LONG_MAX sentinel in every lane
    vmovq   %rdi, %xmm14
    vpbroadcastq %xmm14, %ymm14     # n in every lane
    vpcmpeqq %ymm15, %ymm15, %ymm15 # all ones (for mask inversion)

    # ---------- vector main loop: 4 keys per iteration ----------
.Lvec_outer:
    cmpq    %r10, %r9
    jge     .Ltail_test
    vmovdqu (%rcx,%r9,8), %ymm0     # keys[t..t+3]
    vpxor   %ymm1, %ymm1, %ymm1     # lo = 0 in all lanes
    vmovdqa %ymm14, %ymm2           # hi = n in all lanes

.Lvec_inner:
    vpcmpgtq %ymm1, %ymm2, %ymm5    # active lanes: hi > lo
    vptest  %ymm5, %ymm5
    jz      .Lvec_store             # no active lane -> block finished
    vpsubq  %ymm1, %ymm2, %ymm3     # hi - lo            (non-negative)
    vpsrlq  $1, %ymm3, %ymm3        # (hi - lo) / 2
    vpaddq  %ymm1, %ymm3, %ymm3     # mid = lo + (hi - lo)/2
    vmovdqa %ymm13, %ymm4           # preload gather dest with sentinel
    vmovdqa %ymm5, %ymm6            # gather mask (gather zeroes it)
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm4   # sorted[mid] per active lane
    vpcmpgtq %ymm4, %ymm0, %ymm7    # lt: key > sorted[mid]  -> go right
    vpaddq  %ymm12, %ymm3, %ymm9    # mid + 1
    vpxor   %ymm15, %ymm7, %ymm8    # ge = ~lt
    vpblendvb %ymm7, %ymm9, %ymm1, %ymm1   # lo = lt ? mid+1 : lo
    vpblendvb %ymm8, %ymm3, %ymm2, %ymm2   # hi = ge ? mid   : hi
    jmp     .Lvec_inner

.Lvec_store:
    vmovdqu %ymm1, (%r8,%r9,8)      # idx[t..t+3] = lo
    addq    $4, %r9
    jmp     .Lvec_outer

    # ---------- scalar tail: q % 4 keys (0..3 iterations) ----------
.Ltail_test:
    cmpq    %rdx, %r9
    jge     .Ldone
    movq    (%rcx,%r9,8), %r11      # key = keys[t]
    xorl    %ebx, %ebx              # lo = 0
    movq    %rdi, %r12              # hi = n

.Lscalar_inner:
    cmpq    %r12, %rbx
    jge     .Lscalar_store          # while (lo < hi)
    movq    %r12, %rax
    subq    %rbx, %rax
    shrq    $1, %rax
    addq    %rbx, %rax              # mid = lo + (hi - lo)/2
    movq    (%rsi,%rax,8), %r10     # val = sorted[mid]
    cmpq    %r11, %r10              # compare val vs key (signed)
    leaq    1(%rax), %r10           # mid + 1 (lea preserves flags)
    cmovl   %r10, %rbx              # val <  key -> lo = mid + 1
    cmovge  %rax, %r12              # val >= key -> hi = mid
    jmp     .Lscalar_inner

.Lscalar_store:
    movq    %rbx, (%r8,%r9,8)       # idx[t] = lo
    addq    $1, %r9
    jmp     .Ltail_test

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
