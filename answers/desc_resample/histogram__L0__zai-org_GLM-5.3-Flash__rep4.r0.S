# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 calling convention:
#   rdi = n        (>= 1)
#   rsi = data     (n elements, values in [0, nbins-1])
#   rdx = nbins    (>= 1)
#   rcx = hist     (nbins elements, output only)
#
# Stage 1: zero hist[] using 32-byte AVX2 stores, remainder scalar.
# Stage 2: for each data element, hist[data[i]]++ (scalar, since the
#          increments are data-dependent scatters).
#
# Uses AVX2 (vpxor/vmovdqu); no AVX-512. No function calls.

    .text
    .globl histogram
    .p2align 4

histogram:
    pushq   %rbx                     # callee-saved: holds hist pointer

    movq    %rcx, %rbx               # rbx = hist

    # ---- zero hist[0 .. nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0      # ymm0 = 0
    movq    %rdx, %rax               # rax = nbins remaining

.Lzero_loop:
    cmpq    $4, %rax
    jl      .Lzero_tail
    vmovdqu %ymm0, (%rbx)            # store 4 longs (unaligned-safe)
    addq    $32, %rbx
    subq    $4, %rax
    jmp     .Lzero_loop

.Lzero_tail:
    testq   %rax, %rax
    je      .Lzero_done
    cmpq    $1, %rax
    je      .Lzero_1
    cmpq    $2, %rax
    je      .Lzero_2
    # remainder == 3 (only possibility left, since nbins >= 1)
    vmovdqu %xmm0, (%rbx)            # zero first two
    movq    $0, 16(%rbx)             # zero third
    jmp     .Lzero_done

.Lzero_2:
    movq    $0, 8(%rbx)
.Lzero_1:
    movq    $0, (%rbx)

.Lzero_done:
    vzeroupper                       # clear upper AVX state (hygiene)

    # ---- accumulate: for i in [0, n): hist[data[i]]++ ----
    movq    %rdi, %rcx               # rcx = n

.Linc_loop:
    movq    (%rsi), %rax             # rax = data[i]
    incq    (%rbx,%rax,8)            # hist[data[i]]++
    addq    $8, %rsi
    decq    %rcx
    jne     .Linc_loop

    popq    %rbx
    ret

    # Optional metadata (not required for correctness)
    .size histogram, .-histogram
