    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Register usage:
#   r8  : byte size (n*8 or nbins*8)
#   r9  : end pointer of hist array
#   r10 : scratch
#   r11 : end pointer of data array
#   rax : current element
#   rcx : running pointer (hist during zeroing, kept as hist base later)

histogram:
    # ---- compute hist end pointer: r9 = hist + nbins*8 ----
    mov     %rdx, %r8
    shl     $3, %r8
    lea     (%rcx,%r8), %r9

    # ---- zero hist[0..nbins-1] ----
    vpxor   %xmm0, %xmm0, %xmm0

.zero32:
    lea     32(%rcx), %r10
    cmp     %r9, %r10
    ja      .zero16
    vmovdqu %ymm0, (%rcx)
    add     $32, %rcx
    jmp     .zero32

.zero16:
    lea     16(%rcx), %r10
    cmp     %r9, %r10
    ja      .zero8
    vmovdqu %xmm0, (%rcx)
    add     $16, %rcx

.zero8:
    cmp     %rcx, %r9
    jbe     .zero_done
    movq    $0, (%rcx)
    add     $8, %rcx
    jmp     .zero8

.zero_done:
    # ---- compute data end pointer: r11 = data + n*8 ----
    mov     %rdi, %r8
    shl     $3, %r8
    lea     (%rsi,%r8), %r11

    # ---- main counting loop ----
.count:
    cmp     %r11, %rsi
    jae     .done
    mov     (%rsi), %rax        # v = data[i]
    shl     $3, %rax            # v*8 bytes offset into hist
    incq    (%rcx,%rax)         # hist[v]++
    add     $8, %rsi
    jmp     .count

.done:
    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
