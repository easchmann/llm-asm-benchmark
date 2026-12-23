# void histogram(long n, const long *data, long nbins, long *hist)
# System V ABI:
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
# Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi, r8, r9, ymm0),
# so no prologue / no callee-saved preservation is needed.

    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # ---- Phase A: zero hist[0 .. nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0        # ymm0 = 0 (VEX form clears upper bits)
    movq    %rcx, %r8                  # r8 = running write pointer into hist
    leaq    (%rcx,%rdx,8), %r9         # r9 = one past the last hist element

.Lzero_vec:                            # store 4 longs (32 B) per iteration
    movq    %r9, %rax
    subq    %r8, %rax                  # rax = bytes remaining
    cmpq    $32, %rax
    jl      .Lzero_tail                # fewer than 4 whole elements left
    vmovdqu %ymm0, (%r8)               # hist[k..k+3] = 0 (unaligned store)
    addq    $32, %r8
    jmp     .Lzero_vec

.Lzero_tail:                           # store 1 long (8 B) per iteration
    cmpq    %r9, %r8
    jae     .Lzero_done                # while (r8 < r9)
    movq    $0, (%r8)
    addq    $8, %r8
    jmp     .Lzero_tail
.Lzero_done:

    # ---- Phase B: for i in [0,n): hist[data[i]]++ ----
    xorl    %r8d, %r8d                 # r8 = i = 0
    testq   %rdi, %rdi
    jle     .Lcount_done               # nothing to do if n <= 0
.Lcount_loop:
    movq    (%rsi,%r8,8), %rax         # rax = data[i]  (0 <= rax < nbins)
    incq    (%rcx,%rax,8)              # hist[data[i]] += 1
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lcount_loop               # loop while i < n
.Lcount_done:

    # ---- Epilogue ----
    vzeroupper
    ret
    .size   histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
