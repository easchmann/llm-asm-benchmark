# ---------------------------------------------------------------------------
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64:  n    -> rdi
#                  data -> rsi
#                  nbins-> rdx
#                  hist -> rcx
#
# Strategy:
#   1. Zero hist[0..nbins-1] with 32/16/8-byte unaligned stores.
#   2. nbins <= 8 : AVX2 "register histogram" over 8-element chunks.
#      Each chunk's 8 longs are narrowed to dwords, then rotated 8 times
#      (vpermd with the constant index vector {1,2,3,4,5,6,7,0}) and
#      compared against the fixed bin vector {0..7}; matching masks are
#      subtracted from a dword accumulator, so every element is compared
#      against every bin exactly once per chunk.  The accumulator is
#      flushed into hist at least once per 2^27 elements, so the dword
#      lanes can never overflow.
#   3. All remaining elements (n mod 8 after the fast path, or the whole
#      array when nbins >= 9) go through a plain scalar loop:
#         *(long*)(hist + value) += 1;
#
# Fixes relative to the previous attempt:
#   - The zeroing tail used a 16-byte store where only 8 bytes could
#     remain (e.g. nbins = 1, 2, 3 or 7), writing past hist's end when
#     history bytes < 16 or exactly 8 bytes were left after a 16-byte
#     store.  The final leftover is now stored with an 8-byte vmovq.
#   - Four longs span 32 bytes (not 16), so each half-chunk is loaded with
#     a 32-byte vmovdqu and narrowed with vpermd using {0,2,4,6,...} to
#     pick the low dword of each long (values are all in [0, nbins-1],
#     so the high dword of each long is zero and can be discarded).
#   - The rotation uses the CONSTANT index vector {1,2,3,4,5,6,7,0}:
#     vpermd with this vector rotates the data by one lane per step, so
#     over 8 steps every element meets every bin exactly once (an
#     incrementing index vector would compose incorrectly and skip
#     combinations).
# ---------------------------------------------------------------------------

    .text
    .globl  histogram
    .type   histogram, @function
    .align  16

histogram:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp               # 32-byte scratch slot for small flushes

    mov     %rdx, %rbp              # rbp = nbins
    mov     %rcx, %rbx              # rbx = hist

# ---------------- Phase A: zero hist[0 .. nbins-1] -------------------------
    lea     (%rbx,%rbp,8), %r11     # r11 = hist + 8*nbins  (byte end)
    mov     %rbx, %rax
    vpxor   %ymm6, %ymm6, %ymm6     # zero vector
.Lzero32:
    lea     32(%rax), %r10
    cmp     %r11, %r10
    ja      .Lzero_tail
    vmovdqu %ymm6, (%rax)
    add     $32, %rax
    jmp     .Lzero32
.Lzero_tail:
    mov     %r11, %r10
    sub     %rax, %r10              # remaining bytes; multiple of 8, in {0,8,16,24}
    cmp     $16, %r10
    jb      .Lzero8
    vmovdqu %xmm6, (%rax)           # 16-byte store (safe: >= 16 bytes remain)
    add     $16, %rax
.Lzero8:
    cmp     %rax, %r11
    jbe     .Lzero_done
    vmovq   %xmm6, (%rax)           # exactly 8 bytes remain: 8-byte store only
.Lzero_done:

# ---------------- Phase B: pick counting path ------------------------------
    cmp     $8, %rbp
    jbe     .Lfast_setup
    jmp     .Lscalar_path

# ---------------- Phase B1: AVX2 fast path (nbins <= 8) ---------------------
.Lfast_setup:
    vpxor   %ymm3, %ymm3, %ymm3             # ymm3 = accumulator (8 dwords)
    vmovdqa .Lbins(%rip),   %ymm1           # bin identity {0,1,2,3,4,5,6,7}
    vmovdqa .Lrot(%rip),    %ymm2           # rotation indices {1,2,3,4,5,6,7,0}
    vmovdqa .Lnarrow(%rip), %ymm4           # narrowing indices {0,2,4,6,...}
    mov     %rsi, %r12                      # r12 = data cursor (bytes)
    mov     %rdi, %r13
    and     $7, %r13                        # r13 = n mod 8  (tail elements)
    mov     %rdi, %r10
    shr     $3, %r10                        # r10 = floor(n/8) chunks left
    mov     $134217728, %r14                # flush budget (2^27 elements)

.Lchunk_loop:
    sub     $8, %r14                        # budget -= 8 (one chunk)
    jns     .Lchunk_body

    # ---- mid-loop flush of the accumulator ----
    cmp     $8, %rbp
    je      .Lmid_flush8
    # nbins 1..7: scalar flush via stack scratch (never writes past hist end)
    vmovdqu %ymm3, (%rsp)
    xor     %edx, %edx
.Lmidf1:
    movl    (%rsp,%rdx,4), %eax             # zero-extend dword count
    addq    %rax, (%rbx,%rdx,8)             # hist[b] += count
    inc     %rdx
    cmp     %rbp, %rdx
    jl      .Lmidf1
    vpxor   %ymm3, %ymm3, %ymm3
    jmp     .Lmid_flush_done
.Lmid_flush8:
    # nbins == 8: widen both halves to qwords, add to hist[0..7]
    vextracti128 $0, %ymm3, %xmm7
    vpmovsxdq   %xmm7, %ymm8                # bins 0..3 as qwords
    vextracti128 $1, %ymm3, %xmm7
    vpmovsxdq   %xmm7, %ymm9                # bins 4..7 as qwords
    vmovdqu     (%rbx),  %ymm10
    vpaddq      %ymm8, %ymm10, %ymm10
    vmovdqu     %ymm10,  (%rbx)
    vmovdqu     32(%rbx), %ymm10
    vpaddq      %ymm9, %ymm10, %ymm10
    vmovdqu     %ymm10,  32(%rbx)
    vpxor   %ymm3, %ymm3, %ymm3
.Lmid_flush_done:
    mov     $134217728, %r14                # reset flush budget

.Lchunk_body:
    test    %r10, %r10
    jz      .Lchunks_done

    # narrow 8 longs -> 8 dwords into ymm0
    vmovdqu     (%r12),   %ymm8             # longs 0..3
    vmovdqu     32(%r12), %ymm9             # longs 4..7
    vpermd      %ymm8, %ymm4, %ymm8         # low dwords of longs 0..3
    vpermd      %ymm9, %ymm4, %ymm9         # low dwords of longs 4..7
    vinserti128 $1, %xmm9, %ymm8, %ymm0     # ymm0 = 8 dword values
    add         $64, %r12                   # next chunk

    # 8 rotate/compare/accumulate steps: acc lane j ++ for each datum == j
    .rept 8
        vpermd   %ymm0, %ymm2, %ymm0         # rotate data by one lane
        vpcmpeqd %ymm1, %ymm0, %ymm5         # match mask (all-ones if equal)
        vpsubd   %ymm5, %ymm3, %ymm3         # acc -= mask  (i.e. acc += 1)
    .endr

    dec     %r10
    jmp     .Lchunk_loop

.Lchunks_done:
    # ---- final unconditional flush (acc may be zero: adds zeros, harmless)
    cmp     $8, %rbp
    je      .Lfin_flush8
    vmovdqu %ymm3, (%rsp)
    xor     %edx, %edx
.Lfinf1:
    movl    (%rsp,%rdx,4), %eax
    addq    %rax, (%rbx,%rdx,8)
    inc     %rdx
    cmp     %rbp, %rdx
    jl      .Lfinf1
    jmp     .Ltail
.Lfin_flush8:
    vextracti128 $0, %ymm3, %xmm7
    vpmovsxdq   %xmm7, %ymm8
    vextracti128 $1, %ymm3, %xmm7
    vpmovsxdq   %xmm7, %ymm9
    vmovdqu     (%rbx),  %ymm10
    vpaddq      %ymm8, %ymm10, %ymm10
    vmovdqu     %ymm10,  (%rbx)
    vmovdqu     32(%rbx), %ymm10
    vpaddq      %ymm9, %ymm10, %ymm10
    vmovdqu     %ymm10,  32(%rbx)

# ---------------- Phase B2: scalar tail / general path ----------------------
.Ltail:
    test    %r13, %r13
    jz      .Ldone
.Ltail_loop:
    mov     (%r12), %rax                    # data element (guaranteed 0..nbins-1)
    addq    $1, (%rbx,%rax,8)               # hist[value] += 1
    add     $8, %r12
    dec     %r13
    jnz     .Ltail_loop

.Ldone:
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# Whole-array scalar path (nbins >= 9)
.Lscalar_path:
    mov     %rsi, %r12
    mov     %rdi, %r13
    jmp     .Ltail_loop

# ---------------- Read-only constants ---------------------------------------
    .section .rodata
    .align 32
.Lbins:                                     # bin identity per lane
    .long   0,1,2,3,4,5,6,7
    .align 32
.Lrot:                                      # constant +1-lane rotation indices
    .long   1,2,3,4,5,6,7,0
    .align 32
.Lnarrow:                                   # pick low dword of each long
    .long   0,2,4,6,0,0,0,0
