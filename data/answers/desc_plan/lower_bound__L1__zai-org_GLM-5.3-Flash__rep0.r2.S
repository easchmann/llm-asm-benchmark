# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# For each query t in 0..q-1:
#   idx[t] = smallest i in 0..n such that i == n or sorted[i] >= keys[t]
#
# GNU as, AT&T syntax, System V x86-64. Uses AVX2 (no AVX-512).
#
# Register usage:
#   rbx : remaining query count (starts at q)
#   r12 : keys pointer (advanced 8 bytes per query)
#   r13 : idx  pointer (advanced 8 bytes per query)
#   r14 : n
#   rdx : vector byte limit = 8 * (n & ~3)
#   rax : chunk byte offset in the vector loop
#   r10 : current key (integer copy for scalar tail)
#   r11 : mask / lane / element index
#   ymm0: broadcast key, ymm1: loaded chunk
#   rsi : sorted base (kept as-is from the caller)

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdx, %rbx              # rbx = q (queries remaining)
    mov     %rcx, %r12              # r12 = keys
    mov     %r8,  %r13              # r13 = idx
    mov     %rdi, %r14              # r14 = n
    and     $-4,  %rdi              # n & ~3            (rdi still holds n)
    lea     (,%rdi,8), %rdx         # rdx = 8*(n & ~3): bytes covered by
                                    # whole 4-element vector chunks

.Lquery:
    # K = keys[t]; broadcast to all lanes of ymm0
    mov     (%r12), %r10
    vmovq   %r10, %xmm0
    vpbroadcastq %xmm0, %ymm0

    xor     %eax, %eax              # chunk byte offset = 0

.Lvloop:
    cmp     %rdx, %rax              # compute rax - rdx
    jae     .Ltail                  # all full chunks done -> scalar tail

    # load 4 qwords: sorted[i..i+3], i = rax/8
    vmovdqu (%rsi,%rax), %ymm1
    # per-lane all-ones iff K > sorted[i+j] (that lane is before the answer)
    vpcmpgtq %ymm1, %ymm0, %ymm1
    vmovmskpd %ymm1, %r11d          # collect 4 sign bits into bits 0..3
    cmp     $15, %r11d
    je      .Lvnext                 # all four < K -> next chunk

    # answer is in this chunk: lowest lane where K <= sorted[...]
    not     %r11d
    and     $15,  %r11d             # nonzero, since mask != 15
    bsf     %r11d, %r11d            # lane = index of lowest qualifying element
    shr     $3,   %rax              # rax/8 = chunk's first element index
    add     %rax, %r11              # r11 = full element index
    jmp     .Lstore

.Lvnext:
    add     $32,  %rax
    jmp     .Lvloop

.Ltail:
    # scalar scan of the n mod 4 leftover elements (at most 3)
    mov     %rdx, %r11
    shr     $3,   %r11              # first leftover element index
.Ltailloop:
    cmp     %r14, %r11              # i < n ?   (r11 - n)
    jae     .Lnotfound
    cmp     %r10, (%rsi,%r11,8)     # sorted[i] - K
    jge     .Lstore                 # sorted[i] >= K -> answer is i
    inc     %r11
    jmp     .Ltailloop

.Lnotfound:
    mov     %r14, %r11              # every element < K -> idx = n

.Lstore:
    mov     %r11, (%r13)            # idx[t] = result
    add     $8,   %r12
    add     $8,   %r13
    dec     %rbx
    jnz     .Lquery

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.Lfe:
    .size   lower_bound, .Lfe-lower_bound
