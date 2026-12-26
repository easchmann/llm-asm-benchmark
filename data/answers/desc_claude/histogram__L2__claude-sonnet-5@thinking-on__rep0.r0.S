# void histogram(long n, const long *data, long nbins, long *hist)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Algorithm:
#   1) Zero out hist[0 .. nbins-1]  (vectorized with AVX2, 4 longs at a time)
#   2) For each element in data[], increment hist[data[i]]

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save args into stable registers; we only use caller-saved regs here,
    # no calls are made so no need to preserve callee-saved beyond ABI rules.
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # ---- Phase 1: zero hist[0 .. nbins-1] ----
    xor     %r8, %r8          # r8 = index
    mov     %rdx, %r9         # r9 = nbins
    mov     %r9, %r10
    and     $-4, %r10         # r10 = nbins rounded down to multiple of 4

    vpxor   %ymm0, %ymm0, %ymm0

.zero_vec_loop:
    cmp     %r10, %r8
    jge     .zero_rem_loop
    vmovdqu %ymm0, (%rcx,%r8,8)
    add     $4, %r8
    jmp     .zero_vec_loop

.zero_rem_loop:
    cmp     %r9, %r8
    jge     .zero_done
    movq    $0, (%rcx,%r8,8)
    inc     %r8
    jmp     .zero_rem_loop

.zero_done:
    vzeroupper

    # ---- Phase 2: accumulate histogram ----
    xor     %r8, %r8          # r8 = i, loop counter

.hist_loop:
    cmp     %rdi, %r8
    jge     .hist_done
    mov     (%rsi,%r8,8), %rax   # rax = data[i]
    incq    (%rcx,%rax,8)        # hist[data[i]]++
    inc     %r8
    jmp     .hist_loop

.hist_done:
    ret

    .size histogram, .-histogram
