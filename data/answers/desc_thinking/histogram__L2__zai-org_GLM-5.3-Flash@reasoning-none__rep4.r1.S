# ============================================================================
#  void histogram(long n, const long *data, long nbins, long *hist)
#
#  System V AMD64 (Linux):   %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
#
#  hist[b] = |{ i : data[i] == b }|   for 0 <= b < nbins
#
#  hist[] is zero-filled first (its incoming contents are undefined).
#  Counting is done with AVX2 vector compares when the machine has AVX2 and
#  nbins is small (<= 4); otherwise a plain scalar loop is used.  The vector
#  version walks the data in 512-element blocks so all passes over one block
#  stay in L1.  Leftover elements (< 4) are handled scalar.
# ============================================================================

        .text
        .globl  histogram
        .type   histogram, @function
        .p2align 4
histogram:
        mov     %rcx, %r9               # keep hist pointer in r9 (cpuid clobbers rcx)
        push    %rbx                    # callee saved; cpuid clobbers it
        push    %rdx                    # save nbins (cpuid clobbers rdx)
        xor     %r8d, %r8d              # flag: "machine has AVX"
        mov     $1, %eax
        cpuid                           # leaf 1: feature bits in ecx
        and     $0x18000000, %ecx       # OSXSAVE (27) | AVX (28)
        cmp     $0x18000000, %ecx
        jne     .Lzero_sse              # no AVX: SSE2 zeroing, scalar counting
        inc     %r8d                    # AVX present: may need vzeroupper
        xor     %ecx, %ecx
        xgetbv                          # XCR0 -> edx:eax
        and     $0x6, %eax              # XMM and YMM state enabled?
        cmp     $0x6, %eax
        jne     .Lzero_sse
        mov     $7, %eax
        xor     %ecx, %ecx
        cpuid                           # leaf 7
        test    $0x20, %ebx             # AVX2 (bit 5 of ebx)?
        jz      .Lzero_sse
        pop     %rdx
        pop     %rbx
        jmp     .Lzero_ymm

# ---------------------------------------------------------------------------
# AVX2 machine: zero hist with 256-bit stores, pick counting strategy.
# ---------------------------------------------------------------------------
.Lzero_ymm:
        vpxor   %xmm0, %xmm0, %xmm0
        mov     %rdx, %rax              # bytes = nbins * 8
        shl     $3, %rax
        mov     %r9, %rcx
.Lzy128:
        cmp     $128, %rax
        jb      .Lzy32
        vmovdqu %ymm0, (%rcx)
        vmovdqu %ymm0, 32(%rcx)
        vmovdqu %ymm0, 64(%rcx)
        vmovdqu %ymm0, 96(%rcx)
        add     $128, %rcx
        sub     $128, %rax
        jmp     .Lzy128
.Lzy32:
        cmp     $32, %rax
        jb      .Lzy8
        vmovdqu %ymm0, (%rcx)
        add     $32, %rcx
        sub     $32, %rax
        jmp     .Lzy32
.Lzy8:
        cmp     $8, %rax
        jb      .Lzpick
        vmovq   %xmm0, (%rcx)
        add     $8, %rcx
        sub     $8, %rax
        jmp     .Lzy8
.Lzpick:
        cmp     $4, %rdx                # vector counting only for small nbins
        ja      .Lscalar_vz
        # fall through to vector counting

# ---------------------------------------------------------------------------
# Vector counting (nbins <= 4): bin-major over L1-sized data blocks.
# in: %rdi = n, %rsi = data, %rdx = nbins, %r9 = hist
# ---------------------------------------------------------------------------
.Lcount_vec:
        test    %rdx, %rdx              # defensive: nbins == 0 -> nothing to do
        jz      .Lvdone
        lea     (%rsi,%rdi,8), %rdi     # %rdi = one past last data byte
.Lvblock:
        lea     4096(%rsi), %rax
        cmp     %rdi, %rax
        ja      .Lvpartial              # less than a full block remains
        lea     4096(%rsi), %r10        # end of this 512-element block
        xor     %r8d, %r8d              # b = 0
.Lvbins:
        mov     %r8, %rax
        vmovq   %rax, %xmm1
        vpbroadcastq %xmm1, %ymm1       # broadcast bin value b
        vpxor   %ymm2, %ymm2, %ymm2     # 4 parallel counters
        mov     %rsi, %rcx              # chunk cursor (rsi stays at block start)
.Lvloop:
        vmovdqu (%rcx), %ymm3
        vmovdqu 32(%rcx), %ymm4
        vmovdqu 64(%rcx), %ymm5
        vmovdqu 96(%rcx), %ymm6
        vpcmpeqq %ymm1, %ymm3, %ymm3    # lane == b ? all-ones : 0
        vpcmpeqq %ymm1, %ymm4, %ymm4
        vpcmpeqq %ymm1, %ymm5, %ymm5
        vpcmpeqq %ymm1, %ymm6, %ymm6
        vpsubq  %ymm3, %ymm2, %ymm2     # counter += (lane == b)   (mask = -1)
        vpsubq  %ymm4, %ymm2, %ymm2
        vpsubq  %ymm5, %ymm2, %ymm2
        vpsubq  %ymm6, %ymm2, %ymm2
        add     $128, %rcx
        cmp     %r10, %rcx
        jb      .Lvloop
        vextracti128 $1, %ymm2, %xmm3   # horizontal add of the 4 counters
        vpaddq  %xmm2, %xmm3, %xmm3
        vpshufd $14, %xmm3, %xmm4
        vpaddq  %xmm4, %xmm3, %xmm3
        vmovq   %xmm3, %r11
        add     %r11, (%r9,%r8,8)
        inc     %r8
        cmp     %rdx, %r8
        jb      .Lvbins
        mov     %r10, %rsi              # advance to next block
        jmp     .Lvblock

.Lvpartial:                             # < 512 elements remain
        mov     %rdi, %rax
        sub     %rsi, %rax              # remaining bytes
        and     $-32, %rax
        lea     (%rsi,%rax,1), %r10     # end of whole remaining vectors
        cmp     %rsi, %r10
        je      .Lvtail
        xor     %r8d, %r8d
.Lvpbins:
        mov     %r8, %rax
        vmovq   %rax, %xmm1
        vpbroadcastq %xmm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        mov     %rsi, %rcx
.Lvploop:
        vmovdqu (%rcx), %ymm3
        vpcmpeqq %ymm1, %ymm3, %ymm3
        vpsubq  %ymm3, %ymm2, %ymm2
        add     $32, %rcx
        cmp     %r10, %rcx
        jb      .Lvploop
        vextracti128 $1, %ymm2, %xmm3
        vpaddq  %xmm2, %xmm3, %xmm3
        vpshufd $14, %xmm3, %xmm4
        vpaddq  %xmm4, %xmm3, %xmm3
        vmovq   %xmm3, %r11
        add     %r11, (%r9,%r8,8)
        inc     %r8
        cmp     %rdx, %r8
        jb      .Lvpbins
        mov     %r10, %rsi
.Lvtail:                                # final 0..3 elements
        cmp     %rdi, %rsi
        jae     .Lvdone
.Lvtloop:
        mov     (%rsi), %rax
        incq    (%r9,%rax,8)
        add     $8, %rsi
        cmp     %rdi, %rsi
        jb      .Lvtloop
.Lvdone:                                # vector path used YMM: clean up
        vzeroupper
        ret

# ---------------------------------------------------------------------------
# SSE2 zeroing (machines without AVX2), then scalar counting.
# ---------------------------------------------------------------------------
.Lzero_sse:
        pop     %rdx
        pop     %rbx
        pxor    %xmm0, %xmm0
        mov     %rdx, %rax
        shl     $3, %rax
        mov     %r9, %rcx
.Lzs16:
        cmp     $16, %rax
        jb      .Lzs8
        movups  %xmm0, (%rcx)
        add     $16, %rcx
        sub     $16, %rax
        jmp     .Lzs16
.Lzs8:
        cmp     $8, %rax
        jb      .Lzcheck
        movq    %xmm0, (%rcx)
        add     $8, %rcx
        sub     $8, %rax
        jmp     .Lzs8
.Lzcheck:
        test    %r8d, %r8d              # AVX present? (no VEX was used, so this
        jz      .Lscalar_count          # vzeroupper is only belt-and-braces)
        vzeroupper
        jmp     .Lscalar_count

# Reached from the AVX2 path when nbins > 4: we used 256-bit stores, so
# clear the upper YMM halves before running the pure scalar loop.
.Lscalar_vz:
        vzeroupper
        jmp     .Lscalar_count

# ---------------------------------------------------------------------------
# Scalar counting: hist[data[i]]++ for every element (any nbins).
# in: %rdi = n, %rsi = data, %r9 = hist
# ---------------------------------------------------------------------------
        .p2align 4
.Lscalar_count:
        lea     (%rsi,%rdi,8), %r10     # one past last byte
.Lsquad:
        lea     32(%rsi), %rax          # 4 or more elements left?
        cmp     %r10, %rax
        ja      .Lsone
        mov     (%rsi), %rax
        mov     8(%rsi), %rdx
        mov     16(%rsi), %r11
        mov     24(%rsi), %r8
        incq    (%r9,%rax,8)
        incq    (%r9,%rdx,8)
        incq    (%r9,%r11,8)
        incq    (%r9,%r8,8)
        add     $32, %rsi
        jmp     .Lsquad
.Lsone:
        cmp     %r10, %rsi
        jae     .Ldone
        mov     (%rsi), %rax
        incq    (%r9,%rax,8)
        add     $8, %rsi
        jmp     .Lsone
.Ldone:
        ret

        .size   histogram, .-histogram

        .section .note.GNU-stack,"",@progbits
