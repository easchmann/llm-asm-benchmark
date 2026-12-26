# void histogram(long n, const long *data, long nbins, long *hist)
# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Correction vs. the earlier plan: the planned "per-bin pass writes
# hist[b..b+3] from all four accumulator lanes" is doubly wrong -- every lane
# counted value b (not b, b+1, b+2, b+3) and the unconditional 4-qword store
# writes past the end of hist whenever nbins is not a multiple of 4 (this is
# what caused "write outside the array" for size 1x1).  Replaced with an
# O(n) scatter: zero hist (vectorized 32-byte stores, scalar qword tail),
# then walk data and increment hist[data[i]] directly; the value is
# guaranteed to be in [0, nbins-1], so the scaled index always stays inside
# hist.  Only one qword of hist is ever written per data element, and each
# histogram entry is written only via increments, so no entry can be written
# out of bounds.  Data is consumed four qwords at a time with vmovdqu +
# extraction; the tail elements are handled scalar.

    .text
    .p2align 4
    .globl histogram
histogram:
    push %rbx
    push %r12
    push %r13

    mov %rdi, %r13              # r13 = n
    mov %rsi, %rbx              # rbx = data base
    mov %rcx, %r12              # r12 = hist base

    vpxor %ymm15, %ymm15, %ymm15    # ymm15 = zero vector

# -------------------------------------------------------------------
# Zero-fill hist (nbins qwords).  hist is only guaranteed 8-byte aligned,
# so use unaligned 32-byte stores plus a qword tail.
# -------------------------------------------------------------------
    lea (%r12,%rdx,8), %r11     # r11 = one-past-the-end byte pointer
    mov %r12, %r10              # r10 = running fill pointer
.Lzf:
    mov %r11, %rax
    sub %r10, %rax              # bytes remaining
    cmp $32, %rax
    jl .Lzf_tail
    vmovdqu %ymm15, (%r10)      # zero 32 bytes (unaligned store)
    add $32, %r10
    jmp .Lzf
.Lzf_tail:
    cmp %r11, %r10
    jae .Lzf_done
    movq $0, (%r10)             # zero the last 1..3 qwords
    add $8, %r10
    jmp .Lzf_tail
.Lzf_done:

# -------------------------------------------------------------------
# Scatter: for each element d in data, increment hist[d].
# -------------------------------------------------------------------
    mov %rbx, %rsi              # running data pointer
    mov %r13, %rcx              # remaining element count

.Lmain_vec:
    cmp $4, %rcx
    jl .Lmain_tail
    vmovdqu (%rsi), %ymm0       # four longs (unaligned load is safe)
    add $32, %rsi
    vextracti128 $1, %ymm0, %xmm1   # xmm1 = elements 2,3
    vmovq  %rax, %xmm0          # element 0
    vpextrq $1, %xmm0, %r8      # element 1
    vmovq  %r9,  %xmm1          # element 2
    vpextrq $1, %xmm1, %r10     # element 3
    incq (%r12,%rax,8)
    incq (%r12,%r8,8)
    incq (%r12,%r9,8)
    incq (%r12,%r10,8)
    sub $4, %rcx
    jmp .Lmain_vec

.Lmain_tail:
    test %rcx, %rcx
    jz .Ldone
.Ltail_loop:
    mov (%rsi), %rax            # one long
    incq (%r12,%rax,8)
    add $8, %rsi
    dec %rcx
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret
