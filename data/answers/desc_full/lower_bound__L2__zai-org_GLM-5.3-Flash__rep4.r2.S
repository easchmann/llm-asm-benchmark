# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Vectorized binary search: processes 4 queries at a time with AVX2.
# Each lane performs its own binary search maintaining the invariant:
#   lo <= answer <= hi, with hi initialized to n and lo to 0.
# Indices are clamped to n-1 before gathering so that lanes that
# have already converged (possibly at index n) never read out of bounds;
# such lanes are provably unaffected by updates either way.
# A scalar binary search handles the final q % 4 queries.
#
# NOTE on AT&T syntax for gathers: the operand order is the full
# reversal of the Intel order, so the AVX2 mask register comes FIRST:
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

    # ymm6 = all ones (gather mask; AVX2 gathers leave the mask unchanged)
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

    # mid = lo + (hi - lo)/2
    vpsubq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3

    # clamp mid to n-1 (needed for converged lanes with lo == hi == n)
    vpcmpgtq %ymm7, %ymm3, %ymm5    # mid > n-1 ?
    vpblendvb %ymm5, %ymm7, %ymm3, %ymm3

    # gather sorted[mid] for every lane:
    # mask (ymm6) first, memory second, destination (ymm4) last
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm4

    # whenever key > gathered: lo = mid+1, otherwise: hi = mid
    vpcmpgtq %ymm4, %ymm0, %ymm5    # ymm5 = lanes with key > gathered
    vpaddq  %ymm10, %ymm3, %ymm8    # mid + 1
    vpblendvb %ymm5, %ymm8, %ymm1, %ymm1    # lo update
    vpxor   %ymm6, %ymm5, %ymm5     # invert mask
    vpblendvb %ymm5, %ymm3, %ymm2, %ymm2    # hi update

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
    cmp     (%rsi,%rcx,8), %rax # key - sorted[mid]
    jge     .Lshi               # key >= sorted[mid] -> hi = mid
    lea     1(%rcx), %rdi       # lo = mid + 1
    jmp     .Lsbin
.Lshi:
    mov     %rcx, %rdx          # hi = mid
    jmp     .Lsbin
.Lsd:
    mov     %rdi, (%r11)
    add     $8, %r11
    dec     %r9
    jnz     %r9, .Lsq

.Ldone:
    vzeroupper
    pop     %rbx
    ret

    .size   lower_bound, . - lower_bound
```

Wait — I spotted a typo I introduced in the tail (`jnz %r9, .Lsq`). Here is the corrected final version:

```asm
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Vectorized binary search: processes 4 queries at a time with AVX2.
# Each lane performs its own binary search maintaining the invariant:
#   lo <= answer <= hi, with hi initialized to n and lo to 0.
# Indices are clamped to n-1 before gathering so that lanes that
# have already converged (possibly at index n) never read out of bounds;
# such lanes are provably unaffected by updates either way.
# A scalar binary search handles the final q % 4 queries.
#
# NOTE on AT&T syntax for gathers: the operand order is the full
# reversal of the Intel order, so the AVX2 mask register comes FIRST:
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

    # ymm6 = all ones (gather mask; AVX2 gathers leave the mask unchanged)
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

    # mid = lo + (hi - lo)/2
    vpsubq  %ymm1, %ymm2, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3

    # clamp mid to n-1 (needed for converged lanes with lo == hi == n)
    vpcmpgtq %ymm7, %ymm3, %ymm5    # mid > n-1 ?
    vpblendvb %ymm5, %ymm7, %ymm3, %ymm3

    # gather sorted[mid] for every lane:
    # mask (ymm6) first, memory second, destination (ymm4) last
    vpgatherqq %ymm6, (%rsi,%ymm3,8), %ymm4

    # whenever key > gathered: lo = mid+1, otherwise: hi = mid
    vpcmpgtq %ymm4, %ymm0, %ymm5    # ymm5 = lanes with key > gathered
    vpaddq  %ymm10, %ymm3, %ymm8    # mid + 1
    vpblendvb %ymm5, %ymm8, %ymm1, %ymm1    # lo update
    vpxor   %ymm6, %ymm5, %ymm5     # invert mask
    vpblendvb %ymm5, %ymm3, %ymm2, %ymm2    # hi update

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
    cmp     (%rsi,%rcx,8), %rax # key - sorted[mid]
    jge     .Lshi               # key >= sorted[mid] -> hi = mid
    lea     1(%rcx), %rdi       # lo = mid + 1
    jmp     .Lsbin
.Lshi:
    mov     %rcx, %rdx          # hi = mid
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
```
