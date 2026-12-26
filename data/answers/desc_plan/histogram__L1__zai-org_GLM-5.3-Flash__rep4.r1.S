# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64: n -> rdi, data -> rsi, nbins -> rdx, hist -> rcx
#
# Phase A: zero hist (vectorized 32-byte stores + scalar tail).
# Phase B: main loop in groups of 4, gather current counts with vpgatherdq,
#          resolve duplicate indices within the group in registers, then do
#          four "cold" final stores.
# Phase C: scalar remainder loop (n mod 4 elements); also the whole-counting
#          fallback when indices do not fit the 32-bit gather index space.
#
# Duplicate handling: the last occurrence of an index in a group must store
# hist_before + (number of occurrences of that index in the group).  The
# accumulator starts at all -1 and every "previous lane equal" pair adds -1,
# so lane k ends at -(1 + c_k); a single vpsubq yields
# gathered + (1 + c_k), the correct final value for every lane.

    .text
    .globl histogram
    .type  histogram, @function
    .align 16
histogram:
    push %rbx
    push %r12
    push %r13

    mov %rcx, %rbx                  # rbx = hist base (zero phase, gather base, store base)
    mov %rsi, %r12                  # r12 = data read pointer

# ---------------- Phase A: zero hist (nbins * 8 bytes) ----------------
    vpxor %xmm0, %xmm0, %xmm0       # ymm0 = zero
    mov %rdx, %rax
    shr $2, %rax                    # number of full 4-element (32-byte) chunks
    test %rax, %rax
    jz .Lzero_tail
.Lzero_vec:
    mov %rax, %r11                  # byte address of chunk (rax-1) needs
    shl $5, %r11                    # a scratch: scale factor 32 is illegal
    vmovups %ymm0, -32(%rbx,%r11)   # chunk (rax-1), unaligned 32-byte store
    dec %rax
    jnz .Lzero_vec
.Lzero_tail:
    mov %rdx, %rax
    and $3, %rax                    # nbins mod 4 leftover elements
    jz .Lzero_done
    mov %rdx, %r11
    sub %rax, %r11                  # nbins - t == number of already-zeroed elements
    shl $3, %r11                    # byte offset of first tail element
.Lzero_tail_loop:
    movq $0, (%rbx,%r11)            # zero element (nbins - t + e), e = 0..t-1
    add $8, %r11
    dec %rax
    jnz .Lzero_tail_loop
.Lzero_done:

# ---------------- Fit check for the vector gather path ----------------
# vpgatherdq consumes 32-bit indices; require nbins-1 <= 0x7FFFFFFF so every
# legal index (values are in [0, nbins-1]) fits in a positive 32-bit word.
    lea -1(%rdx), %rax
    shr $31, %rax
    jnz .Lscalar_all                # huge nbins: entire count goes scalar

# r13 = data + (n & ~3) * 8  (end of the full groups of 4)
    mov %rdi, %r13
    and $-4, %r13
    shl $3, %r13
    add %r12, %r13

# ---------------- Phase B: vector main loop ----------------
# ymm0 = zero constant (from zero phase), ymm1 = all-ones (gather mask),
# ymm13/14/15 = qword lane masks, ymm4 = indices, ymm2 = values,
# ymm5 = negated per-lane counts, ymm6..9 = broadcast indices, ymm10 = scratch.
    vpcmpeqd %ymm1, %ymm1, %ymm1            # all dwords = -1, all gather lanes active
    vpblendd $0x0C, %ymm1, %ymm0, %ymm13    # mask for qword lane 1 (dwords 2,3)
    vpblendd $0x30, %ymm1, %ymm0, %ymm14    # mask for qword lane 2 (dwords 4,5)
    vpblendd $0xF0, %ymm1, %ymm0, %ymm15    # mask for qword lane 3 (dwords 6,7)

    cmp %r13, %r12
    je .Lrem
.Lvec_loop:
    vmovups (%r12), %ymm4                   # 4 qword indices, element k at byte 8k
    vpgatherdq %ymm1, (%rbx,%xmm4,8), %ymm2 # ymm2 = hist[idx_k] for k = 0..3

    vmovdqa %ymm1, %ymm5                    # counts accumulator, init to all -1

    vpermq $0x00, %ymm4, %ymm6              # broadcast i0 (real qwords)
    vpermq $0x55, %ymm4, %ymm7              # broadcast i1
    vpermq $0xAA, %ymm4, %ymm8              # broadcast i2
    vpermq $0xFF, %ymm4, %ymm9              # broadcast i3

    # pair (1 vs 0): only lane 1 may get a -1
    vpcmpeqq %ymm6, %ymm7, %ymm10
    vpand   %ymm13, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm5, %ymm5
    # pair (2 vs 0): only lane 2
    vpcmpeqq %ymm6, %ymm8, %ymm10
    vpand   %ymm14, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm5, %ymm5
    # pair (2 vs 1): only lane 2
    vpcmpeqq %ymm7, %ymm8, %ymm10
    vpand   %ymm14, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm5, %ymm5
    # pair (3 vs 0): only lane 3
    vpcmpeqq %ymm6, %ymm9, %ymm10
    vpand   %ymm15, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm5, %ymm5
    # pair (3 vs 1): only lane 3
    vpcmpeqq %ymm7, %ymm9, %ymm10
    vpand   %ymm15, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm5, %ymm5
    # pair (3 vs 2): only lane 3
    vpcmpeqq %ymm8, %ymm9, %ymm10
    vpand   %ymm15, %ymm10, %ymm10
    vpaddq  %ymm10, %ymm5, %ymm5

    # ymm5 lane k = -(1 + #previous lanes with same index)
    vpsubq  %ymm5, %ymm2, %ymm2             # ymm2 = gathered + 1 + previous-equal count
                                            #        = final count value for that lane

    # extract the four indices
    vmovq    %xmm4, %r8                     # i0
    vpextrq  $1, %xmm4, %rcx                # i1
    vextracti128 $1, %ymm4, %xmm6           # high half: i2, i3
    vmovq    %xmm6, %r9                     # i2
    vpextrq  $1, %xmm6, %rdx                # i3
    # extract the four final values
    vmovq    %xmm2, %rax                    # v0
    vpextrq  $1, %xmm2, %r10                # v1
    vextracti128 $1, %ymm2, %xmm6
    vmovq    %xmm6, %r11                    # v2
    vpextrq  $1, %xmm6, %rsi                # v3

    # cold stores, lane order (for duplicated indices the last, largest
    # count wins, which is exactly the correct final total)
    mov %rax, (%rbx,%r8,8)
    mov %r10, (%rbx,%rcx,8)
    mov %r11, (%rbx,%r9,8)
    mov %rsi, (%rbx,%rdx,8)

    add $32, %r12
    cmp %r13, %r12
    jne .Lvec_loop

# ---------------- Phase C: scalar remainder / fallback ----------------
.Lrem:
    mov %rdi, %rcx
    and $3, %rcx                            # n mod 4 (0..3) iterations
    jz .Ldone
.Lrem_loop:
    mov (%r12), %r8                         # idx (zero-extended naturally: idx >= 0)
    addq $1, (%rbx,%r8,8)                   # hist[idx] += 1 (RMW handles duplicates)
    add $8, %r12
    dec %rcx
    jnz .Lrem_loop
.Ldone:
    vzeroupper
    pop %r13
    pop %r12
    pop %rbx
    ret

# Full-scalar path taken when the 32-bit gather fit check fails.
.Lscalar_all:
    mov %rdi, %rcx                          # count = n
    jmp .Lrem_loop

    .size histogram, .-histogram
