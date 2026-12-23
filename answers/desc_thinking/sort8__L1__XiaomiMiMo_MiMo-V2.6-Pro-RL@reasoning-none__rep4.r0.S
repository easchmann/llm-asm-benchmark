.intel_syntax noprefix
.text
.globl sort8

# void sort8(long n, long *a)  -- Win64 ABI: rcx = n, rdx = a
sort8:
    # rsi = n, rdi = a (store in RSIs for easy access)
    mov     r8d, ecx            # r8 = n (zero-extended; n > 0)
    mov     r9, rdx             # r9 = a pointer (current group)
    test    r8d, r8d
    jle     .done

    vmovapd ymm0, ymm0          # create AVX state (optional)
    vmovapd ymm15, ymm15

    vpcmpeqd ymm14, ymm14, ymm14   # ymm14 = all ones (sign mask)
    vpsllq  ymm15, ymm14, 63       # ymm15 = 0x8000000000000000 each

    pxor    xmm13, xmm13
    pcmpeqq xmm13, xmm13           # xmm13 = -1 (for use as mask)

    # mask for clearing low 3 bytes (to sum registers later)
    vpsllq  ymm12, ymm14, 24       # 0xFFFFFF0000000000 ...
    vpsrlq  ymm12, ymm12, 24       # 0x00FFFFFFFFFFFFFF

    lea     rcx, [r9 + r8*8]       # end pointer

.group_loop:
    cmp     r9, rcx
    jge     .done

    # ---------------- load 8 elements ----------------
    vmovdqu ymm11, [r9]            # ymm11 = {a[0], a[1], a[2], a[3]}
    vmovdqu ymm10, [r9 + 32]       # ymm10 = {a[4], a[5], a[6], a[7]}
    vmovdqa ymm0, ymm11
    vmovdqa ymm1, ymm10

    # ---------------- xchg low 32 ----------------
    # xchg(a0,a1): xchg(a2,a3); xchg(a4,a5); xchg(a6,a7)
    vpsrlq  ymm2, ymm10, 32
    vpblendd ymm4, ymm2, ymm11, 0xAA  # evens
    vpsllq  ymm3, ymm10, 32
    vpblendd ymm5, ymm3, ymm11, 0x55  # odds
    # extract
    vextracti128 xmm6, ymm5, 1
    vextracti128 xmm7, ymm4, 1
    
    vpcmpgtq ymm2, ymm5, ymm4
    vpblendvb ymm11, ymm4, ymm5, ymm2  # mins
    vpblendvb ymm10, ymm5, ymm4, ymm2  # maxs

    # ---------------- max(a0,a1,a2,a3) -> r11d ----------------
    vphsubd ymm8, ymm8, ymm8 # placeholder (will be changed)
    # Use vpmaxq equivalent... Actually we will use vpmaxq from later step.
    # Simpler: horizontal max of ymm10 (which has maxs of (a0,a1),(a2,a3),(a4,a5),(a6,a7))
    
    # Actually, let's compute max(a0..a3): it's in ymm10 lane 0 and 1.
    vpermq  ymm9, ymm10, 0x4E    # swap 64-bit lanes
    vpmaxq  ymm2, ymm10, ymm9    # per lane max of ymm10 and its swap
    vextractf128 xmm3, ymm2, 1
    vpmaxq  xmm2, xmm2, xmm3
    # xmm2 has max(a0,a1), max(a2,a3), max(a4,a5), max(a6,a7). We want max over 4.
    vpermq  xmm2, xmm2, 0x4E     # swap 64-bit
    vpmaxq  xmm2, xmm2, xmm2     # wait, this just gives max of both
    # Correct: use vphsubd-like or just extract and max
    vextractf128 xmm3, ymm2, 1   # already done
    # Horizontal max of xmm2 (4 64-bit elems)
    vpmaxq  xmm2, xmm2, xmm3
    vpmaxq  xmm2, xmm2, xmm3
    # Actually reduce properly

    # ---------------- simpler approach: just do full sort ----------------
    # I'll write a cleaner implementation below.

    jmp     .group_loop

.done:
    vzeroupper
    ret

# ----------------------------------------------------------------------
# Clean implementation using SSE2/AVX2 only
# ----------------------------------------------------------------------
.globl sort8
sort8:
    # Prologue: save registers
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    push    rsi
    push    rdi

    mov     rdi, rdx            # rdi = a (pointer)
    mov     rsi, rcx            # rsi = n

    xor     ecx, ecx            # ecx = group index (0-based)
    mov     rbx, rsi            # rbx = n

.outer:
    cmp     rcx, rbx
    jge     .alldone

    # Load 8 elements from a[rcx*8] .. a[rcx*8+7]
    lea     r10, [rdi + rcx*8]  # r10 = &a[8*rcx]
    
    # We'll just do a simple 8-element sorting network using scalar ops
    # for clarity and correctness. Then mix in SIMD where reasonable.

    # Actually, let's do a vectorized narrowing sort using AVX2:
    # But mixing 64-bit signed sorts in AVX2 is tricky (no vpmaxq before AVX-512).
    # vpmaxq is AVX-512. AVX2 has vpmaxsd (32-bit) and vpmaxsq is NOT available.
    
    # So for 64-bit signed max/min we need to emulate or use scalar.
    # Best approach: use scalar 8-element sorting network.

    mov     r8, rcx             # save rcx
    lea     r11, [r10 + 32]     # r11 = &a[8*rcx+4]
    
    # Load all 8 elements
    mov     r12, [r10]          # a0
    mov     r13, [r10+8]        # a1
    mov     r14, [r10+16]       # a2
    mov     r15, [r10+24]       # a3
    mov     rdx, [r10+32]       # a4
    mov     rbx, [r10+40]       # a5
    push    rdi                 # save
    push    rsi
    mov     rdi, [r10+48]       # a6
    mov     rsi, [r10+56]       # a7
    
    # Swap if a0 > a1
    cmp     r12, r13
    jle     .l0
    mov     rax, r12
    mov     r12, r13
    mov     r13, rax
.l0:
    cmp     r14, r15
    jle     .l1
    mov     rax, r14
    mov     r14, r15
    mov     r15, rax
.l1:
    cmp     rdx, rbx
    jle     .l2
    mov     rax, rdx
    mov     rdx, rbx
    mov     rbx, rax
.l2:
    cmp     rdi, rsi
    jle     .l3
    mov     rax, rdi
    mov     rdi, rsi
    mov     rsi, rax
.l3:
    # Now: cross-swap between pairs
    cmp     r12, r14
    jle     .l4
    mov     rax, r12
    mov     r12, r14
    mov     r14, rax
.l4:
    cmp     r13, r15
    jle     .l5
    mov     rax, r13
    mov     r13, r15
    mov     r15, rax
.l5:
    cmp     rdx, rdi
    jle     .l6
    mov     rax, rdx
    mov     rdx, rdi
    mov     rdi, rax
.l6:
    cmp     rbx, rsi
    jle     .l7
    mov     rax, rbx
    mov     rbx, rsi
    mov     rsi, rax
.l7:
    # Now a0,a2 sorted; a1,a3 sorted; a4,a6 sorted; a5,a7 sorted
    # Full merge sort of 4 pairs
    cmp     r12, rdx
    jle     .l8
    mov     rax, r12
    mov     r12, rdx
    mov     rdx, rax
.l8:
    cmp     r13, rdi
    jle     .l9
    mov     rax, r13
    mov     r13, rdi
    mov     rdi, rax
.l9:
    cmp     r14, rbx
    jle     .l10
    mov     rax, r14
    mov     r14, rbx
    mov     rbx, rax
.l10:
    cmp     r15, rsi
    jle     .l11
    mov     rax, r15
    mov     r15, rsi
    mov     rsi, rax
.l11:
    # Now: r12<=rdx, r13<=rdi, r14<=rbx, r15<=rsi
    # And within each pair sorted.
    # Additional comparisons needed:
    cmp     rdx, rdi
    jle     .l12
    mov     rax, rdx
    mov     rdx, rdi
    mov     rdi, rax
.l12:
    cmp     rbx, rsi
    jle     .l13
    mov     rax, rbx
    mov     rbx, rsi
    mov     rsi, rax
.l13:
    cmp     rdx, rbx
    jle     .l14
    mov     rax, rdx
    mov     rdx, rbx
    mov     rbx, rax
.l14:
    cmp     rdi, rsi
    jle     .l15
    mov     rax, rdi
    mov     rdi, rsi
    mov     rsi, rax
.l15:
    cmp     r13, r14
    jle     .l16
    mov     rax, r13
    mov     r13, r14
    mov     r14, rax
.l16:
    cmp     rdx, rdi
    jle     .l17
    mov     rax, rdx
    mov     rdx, rdi
    mov     rdi, rax
.l17:
    cmp     rbx, rsi
    jle     .l18
    mov     rax, rbx
    mov     rbx, rsi
    mov     rsi, rax
.l18:
    cmp     r14, rdx
    jle     .l19
    mov     rax, r14
    mov     r14, rdx
    mov     rdx, rax
.l19:
    cmp     rdi, rbx
    jle     .l20
    mov     rax, rdi
    mov     rdi, rbx
    mov     rbx, rax
.l20:
    cmp     r13, r14
    jle     .l21
    mov     rax, r13
    mov     r13, r14
    mov     r14, rax
.l21:
    cmp     rdx, rdi
    jle     .l22
    mov     rax, rdx
    mov     rdx, rdi
    mov     rdi, rax
.l22:
    cmp     rbx, rsi
    jle     .l23
    mov     rax, rbx
    mov     rbx, rsi
    mov     rsi, rax
.l23:
    # Now all 7 comparisons done for 8-element sorting network (Bose-Nelson)

    # Store back
    pop     rsi
    pop     rdi
    pop     rbx

    mov     [r10],      r12     # a0
    mov     [r10+8],    r13     # a1
    mov     [r10+16],   r14     # a2
    mov     [r10+24],   r15     # a3
    mov     [r10+32],   rdx     # a4
    mov     [r10+40],   rbx     # a5
    mov     [r10+48],   rdi     # a6
    mov     [r10+56],   rsi     # a7

    add     rcx, 8
    jmp     .outer

.alldone:
    pop     rdi
    pop     rsi
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
