# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# GNU as, AT&T syntax, x86-64 System V, AVX2 (no AVX-512), no calls.

    .text
    .globl  lower_bound
    .p2align 4

# Register map (persistent):
#   r15 = n                 rbx = sorted base
#   r12 = keys cursor       r13 = idx cursor
#   r14 = batches left (q >> 2)
#   r9  = tail queries (q & 3)
#   rdx = fixed iteration count k
# Vector map:
#   ymm0 = lo   ymm1 = hi   ymm5 = keys of batch
#   ymm6 = mid  ymm4 = temp t / d        ymm7 = gathered val / taken mask
#   ymm2 = act mask (destroyed by gather) ymm3 = pristine act copy
#   ymm8 = zero  ymm9 = all-ones  ymm10 = broadcast n  ymm11 = 1 per lane
lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r15              # n
    mov     %rsi, %rbx              # sorted
    mov     %rcx, %r12              # keys
    mov     %r8,  %r13              # idx

    mov     %rdx, %r14
    shr     $2, %r14                # number of full 4-query batches
    mov     %rdx, %r9
    and     $3, %r9                 # leftover queries

    bsr     %r15, %rax              # index of MSB of n (n >= 1 guaranteed)
    lea     1(%rax), %rdx           # k = floor(log2 n) + 1 fixed iterations

    vpxor   %ymm8, %ymm8, %ymm8     # zeros
    vpcmpeqq %ymm9, %ymm9, %ymm9    # all ones
    vpsrlq  $63, %ymm9, %ymm11      # constant 1 per lane
    vmovq   %r15, %xmm0
    vpbroadcastq %xmm0, %ymm10      # constant n per lane

    test    %r14, %r14
    jz      .Ltail

.Lbatch:
    vmovdqu (%r12), %ymm5           # keys[4b..4b+3]
    vpxor   %ymm0, %ymm0, %ymm0     # lo = 0
    vmovdqa %ymm10, %ymm1           # hi = n
    mov     %rdx, %r10              # k iterations

.Linner:
    vpcmpgtq %ymm0, %ymm1, %ymm2    # act = (hi > lo) per lane
    vmovdqa  %ymm2, %ymm3           # pristine copy (gather zeroes its mask)

    vpsubq   %ymm0, %ymm1, %ymm4    # t = hi - lo
    vpsrlq   $1, %ymm4, %ymm4       # t = (hi - lo)/2
    vpaddq   %ymm4, %ymm0, %ymm6    # mid = lo + t   (lo <= mid < hi <= n)

    vpgatherqq %ymm2, (%rbx,%ymm6,8), %ymm7   # val = sorted[mid], mask = act
                                             # inactive lanes: no access

    vpcmpgtq %ymm7, %ymm5, %ymm7    # sorted[mid] < key  <=>  key > val (signed)
    vpand    %ymm3, %ymm7, %ymm7    # taken = cmp & act (frozen lanes: not taken)

    vpaddq   %ymm11, %ymm6, %ymm4   # d = mid + 1
    vpsubq   %ymm0, %ymm4, %ymm3    # d - lo
    vpand    %ymm7, %ymm3, %ymm3
    vpaddq   %ymm3, %ymm0, %ymm0    # taken: lo = mid+1; otherwise lo kept

    vpsubq   %ymm6, %ymm1, %ymm3    # hi - mid
    vpand    %ymm7, %ymm3, %ymm3
    vpaddq   %ymm3, %ymm6, %ymm1    # not taken: hi = mid (frozen lane: no-op,
                                    #   since mid == lo == hi); taken: hi kept

    dec      %r10
    jnz      .Linner

    vmovdqu %ymm0, (%r13)           # idx[4b..4b+3] = lo (final lower bound)
    add     $32, %r12
    add     $32, %r13
    dec     %r14
    jnz     .Lbatch

.Ltail:
    test    %r9, %r9
    jz      .Ldone
.Ltquery:
    mov     (%r12), %rax            # key
    xor     %r10d, %r10d            # lo = 0
    mov     %r15, %r11              # hi = n
.Ltsearch:
    cmp     %r11, %r10              # lo vs hi
    jae     .Ltfound
    mov     %r11, %rdx
    sub     %r10, %rdx
    shr     $1, %rdx
    add     %r10, %rdx              # mid = lo + (hi - lo)/2
    mov     (%rbx,%rdx,8), %rcx     # val = sorted[mid]
    cmp     %rcx, %rax              # flags: key - val
    cmovge  %rdx, %r11              # key >= val: hi = mid
    lea     1(%rdx), %rcx
    cmovl   %rcx, %r10              # key <  val: lo = mid + 1
    jmp     .Ltsearch
.Ltfound:
    mov     %r10, (%r13)
    add     $8, %r12
    add     $8, %r13
    dec     %r9
    jnz     .Ltquery

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .globl  lower_bound
