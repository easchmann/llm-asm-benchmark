    .text
    .globl histogram
    .type  histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI:
#   rdi = n         (>= 1)
#   rsi = data      (n elements, values in [0, nbins-1])
#   rdx = nbins     (>= 1)
#   rcx = hist      (nbins elements, output only)
#
# Clobbers: rax, r8, r9, rsi, rdi, rcx

histogram:
    # --- Step 1: zero hist[0 .. nbins-1] ---
    # rdx = nbins, rcx = hist
    xor     r8d, r8d                # i = 0
.zero_loop:
    cmp     r8, rdx
    jae     .zero_done
    movq    $0, (%rcx, r8, 8)
    inc     r8
    jmp     .zero_loop
.zero_done:

    # --- Step 2: count occurrences ---
    # rdi = n (remaining count), rsi = data pointer, rcx = hist base
    test    rdi, rdi
    je      .done
.count_loop:
    mov     rax, (%rsi)             # value v = data[i], 0 <= v <= nbins-1
    incq    (%rcx, rax, 8)          # hist[v]++
    add     $8, %rsi
    dec     %rdi
    jnz     .count_loop
.done:
    ret

    .size histogram, .-histogram
