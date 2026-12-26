# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI, GNU assembler (AT&T syntax), Linux.
#
# Inputs on entry:
#   rdi = n        (>= 1) count of data elements
#   rsi = data     pointer to n longs, values in [0, nbins-1]
#   rdx = nbins    (>= 1) count of hist elements
#   rcx = hist     output array; initial contents undefined
#
# Phase A zeroes hist using tiered vector stores (256/128/64-bit).
# Phase B then counts each element with a scalar memory increment.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # save the one callee-saved register we need
    push   %rbx

    # rbx = hist base pointer, used for the whole function
    mov    %rcx, %rbx

    # rdx = byte size of hist = nbins * 8
    # (rdx holds nbins on entry; caller-saved, free to clobber)
    shl    $3, %rdx

    # rcx = running pointer for zeroing (starts at hist base)
    mov    %rbx, %rcx

    # ymm0 = all zeros, produced once
    vpxor  %ymm0, %ymm0, %ymm0

    # ---- Phase A: zero hist --------------------------------------------
    # Tier 1: 32 bytes per iteration
.Lzero32:
    cmp    $32, %rdx
    jb     .Lzero16
    vmovdqu %ymm0, (%rcx)
    add    $32, %rcx
    sub    $32, %rdx
    jmp    .Lzero32

    # Tier 2: 16 bytes per iteration
.Lzero16:
    cmp    $16, %rdx
    jb     .Lzero8
    vmovdqu %xmm0, (%rcx)
    add    $16, %rcx
    sub    $16, %rdx
    jmp    .Lzero16

    # Tier 3: 8 bytes per iteration (hist size is always a multiple of 8,
    # so the remainder is exactly drained here; no sub-8-byte tail)
.Lzero8:
    cmp    $8, %rdx
    jb     .Lzeroed
    vmovq  %xmm0, (%rcx)
    add    $8, %rcx
    sub    $8, %rdx
    jmp    .Lzero8

.Lzeroed:
    # ---- Phase B: counting loop -----------------------------------------
    # rdi = n (unchanged so far), rsi = data base (unchanged so far),
    # rbx = hist base. n >= 1, so a do-while form is safe:
    # exactly one entry executes for n == 1.
.Lcount:
    mov    (%rsi), %rax            # rax = data[i] (bin index, 0..nbins-1)
    addq   $1, (%rbx,%rax,8)       # hist[data[i]] += 1
    add    $8, %rsi                # advance to next element
    dec    %rdi
    jnz    .Lcount

    # clear the upper AVX halves before returning to SSE code in the caller
    vzeroupper
    pop    %rbx
    ret

    .size histogram, .-histogram
