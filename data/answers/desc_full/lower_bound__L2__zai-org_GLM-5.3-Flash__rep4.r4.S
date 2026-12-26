# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Vectorized binary search: processes 4 queries at a time with AVX2.
# Each lane performs its own binary search maintaining the invariant:
#   lo <= answer <= hi, with lo initialized to 0 and hi to n.
# Indices are clamped to n-1 before gathering so that lanes that have
# already converged at index n never read out of bounds; such lanes are
# provably unaffected by the updates either way.
# Updates are done with mask arithmetic (all-ones / all-zero masks from
# vpcmpgtq combined via vpand), which is unambiguous in AT&T syntax.
# A scalar binary search handles the final q % 4 queries.
#
# Gather syntax note: as with all AT&T instructions, operands are the
# reverse of the Intel order, so the mask register comes FIRST:
#   vpgatherqq <mask>, (<base>,<index>,scale), <dst>

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .align  16
lower_bound:
    push    %rbx

    # rbx = n (kept for the scalar tail)
    mov     %rdi, %rbx

    # ymm7 = broadcast(n-1), ymm9 = broadcast(n), ymm10 = broadcast(1)
    lea     -1(%rdi), %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm7
    vmovq   %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm9
    mov     $1, %eax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm10

    # ymm6 = all ones (gather mask; untouched lanes are re-gathered anyway)
    vpcmpeqd %ymm6, %ymm6, %ymm6

    mov     %rdx, %r9           # r9 = number of queries left
    mov     %rcx, %r10          # r10 = keys pointer
    mov     %r8,  %r11          # r11 = idx pointer

.Lchunk:
    cmp     $4, %r9
    jb      .Ltail
    sub     $4, %r9

    vmovdqu (%r10), %ymm0       # ymm0 = 4 keys
    add     $32, %r10
    vpxor   %ymm1, %ymm1, %ymm1 # ymm1 = lo = 0
    vmovdqa %ymm9, %ymm2        # ymm2 = hi = n

.Lsearch:
    vpcmpgtq %ymm1, %ymm2, %ymm5    # ymm5 = lanes with hi > lo
    vptest  %ymm5, %ymm5
    jz      .Lstore

    # mid = lo + (hi - lo)/2   (mid < hi whenever hi > lo)
    vpsubq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3

    # clamp mid to n-1 (only lanes with lo == hi == n are affected):
    #   mid = mid - (mid - (n-1)) & (mid > n-1)
    vpcmpgtq %ymm7, %ymm3, %ymm5    # mid > n-1 ?
    vpsubq  %ymm7, %ymm3, %ymm4     # mid - (n-1)
    vpand   %ymm5, %ymm4, %ymm4
    vpsubq  %ymm4, %ymm3, %ymm3     # clamped mid

    # gather sorted[mid] for every lane:
    # mask (ymm6) first, memory second, destination (ymm4) last
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm4

    # compare: key > gathered ?
    vpcmpgtq %ymm4, %ymm0, %ymm5    # ymm5 = mask (all ones) where key > gathered

    # lo = lo + (mid + 1 - lo) & lomask
    vpaddq  %ymm10, %ymm3, %ymm8    # mid + 1
    vpsubq  %ymm1, %ymm8, %ymm8     # mid + 1 - lo
    vpand   %ymm5, %ymm8, %ymm8
    vpaddq  %ymm8, %ymm1, %ymm1     # lo update (0 delta where unchanged)

    # hi = hi - (hi - mid) & (~lomask)   (sorted[mid] >= key -> hi = mid)
    vpxor   %ymm6, %ymm5, %ymm5     # invert mask
    vpsubq  %ymm3, %ymm2, %ymm8     # hi - mid
    vpand   %ymm5, %ymm8, %ymm8
    vpsubq  %ymm8, %ymm2, %ymm2     # hi update (0 delta where unchanged)

    jmp     .Lsearch

.Lstore:
    vmovdqu %ymm1, (%r11)       # lo == answer for every lane
    add     $32, %r11
    jmp     .Lchunk

.Ltail:
    test    %r9, %r9
    jz      .Ldone

.Lsq:
    mov     (%r10), %rax        # key
    add     $8, %r10
    xor     %edi, %edi          # lo = 0
    mov     %rbx, %rdx          # hi = n
.Lsbin:
    cmp     %rdx, %rdi          # lo >= hi ?
    jae     .Lsd
    mov     %rdx, %rcx
    sub     %rdi, %rcx
    shr     $1, %rcx
    add     %rdi, %rcx          # mid = lo + (hi-lo)/2
    cmp     (%rsi,%rcx,8), %rax # flags = key - sorted[mid]
    jg      .Llo                # key > sorted[mid] -> lo = mid + 1
    mov     %rcx, %rdx          # else sorted[mid] >= key -> hi = mid
    jmp     .Lsbin
.Llo:
    lea     1(%rcx), %rdi       # lo = mid + 1
    jmp     .Lsbin
.Lsd:
    mov     %rdi, (%r11)
    add     $8, %r11
    dec     %r9
    jnz     .Lsq

.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size   lower_bound, . - lower_bound
