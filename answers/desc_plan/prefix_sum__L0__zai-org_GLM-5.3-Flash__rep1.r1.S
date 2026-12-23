# prefix_sum(long n, const long *a, long *out)
# System V AMD64, GNU assembler, AT&T syntax.
# AVX2 path: 4 elements per iteration via a Hillis-Steele in-block prefix
# scan plus a scalar carry propagated between blocks; scalar tail for the
# remaining 0..3 elements. No AVX-512, no calls.

    .text
    .globl  prefix_sum
    .p2align 4
prefix_sum:
    # Args: RDI = n (>=1), RSI = a, RDX = out
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    sub     $8, %rsp            # keep rsp 16-byte aligned (tidiness)

    mov     %rdx, %rbx          # rbx = out base
    xor     %r12d, %r12d        # r12 = running scalar sum (carry), starts 0
    mov     %rdi, %r13
    and     $-4, %r13           # r13 = n & ~3  (number of elements done in vectors)
    xor     %r14d, %r14d        # r14 = byte offset of current block (0)
    vpxor   %xmm7, %xmm7, %xmm7 # zero vector (upper bits of ymm7 zeroed too)

    mov     %r13, %rcx
    shl     $3, %rcx            # rcx = (n & ~3) * 8 = vector phase byte limit
    test    %rcx, %rcx
    jz      .Ltail              # n < 4: no vector iterations at all

.Lvloop:
    vmovdqu (%rsi,%r14), %ymm0          # ymm0 = a[i..i+3]

    # step 1: pairwise sums  t1[j] = a[j] + a[j-1]  (a[-1] = 0)
    vpermq  $0x90, %ymm0, %ymm1         # (a0, a0, a1, a2)
    vpblendd $0x01, %ymm7, %ymm1, %ymm1 # lane0 = 0 => (0, a0, a1, a2)
    vpaddq  %ymm0, %ymm1, %ymm1         # t1 = (a0, a0+a1, a1+a2, a2+a3)

    # step 2: t2[j] = t1[j] + t1[j-2]  (t1[j] = 0 for j < 0) => inclusive prefix
    vpermq  $0x40, %ymm1, %ymm2         # (t1_0, t1_0, t1_0, t1_1)
    vpblendd $0x03, %ymm7, %ymm2, %ymm2 # lanes 0,1 = 0 => (0, 0, t1_0, t1_1)
    vpaddq  %ymm1, %ymm2, %ymm2         # lane j = a[i]+...+a[i+j]

    # add the scalar carry-in (sum of all elements before this block)
    vmovq   %r12, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq  %ymm4, %ymm2, %ymm4         # ymm4 = out[i..i+3]
    vmovdqu %ymm4, (%rbx,%r14)

    # carry-out: total of this block = lane 3 of t2
    vextracti128 $1, %ymm2, %xmm2       # low xmm2 = (prefix2, total)
    vpextrq $1, %xmm2, %rax             # rax = total of block
    add     %rax, %r12                  # r12 = sum through element i+3

    add     $32, %r14                   # next block (4 elements * 8 bytes)
    cmp     %rcx, %r14
    jb      .Lvloop

.Ltail:
    # scalar pass over the remaining n mod 4 elements
    mov     %rdi, %rcx
    shl     $3, %rcx                    # rcx = n * 8 (final byte limit)
    cmp     %rcx, %r14
    jae     .Ldone
.Ltail_loop:
    mov     (%rsi,%r14), %rax           # a[i]
    add     %r12, %rax                  # s += a[i]
    mov     %rax, (%rbx,%r14)           # out[i] = s
    mov     %rax, %r12
    add     $8, %r14
    cmp     %rcx, %r14
    jb      .Ltail_loop

.Ldone:
    add     $8, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
