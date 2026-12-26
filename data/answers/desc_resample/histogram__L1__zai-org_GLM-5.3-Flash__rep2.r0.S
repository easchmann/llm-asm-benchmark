# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi=n, rsi=data, rdx=nbins, rcx=hist
    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # Save hist base pointer in r11; keep an advancing pointer in rcx
    movq    %rcx, %r11

    # ---- Zero hist[0..nbins-1] (vectorized when possible) ----
    movq    %rdx, %r10                  # r10 = remaining bins
    vpxor   %ymm0, %ymm0, %ymm0         # ymm0 = 0 (8 longs at a time)
.Lzero_vec:
    cmpq    $8, %r10
    jb      .Lzero_scalar
    vmovdqu %ymm0, (%r11)
    addq    $64, %r11
    subq    $8, %r10
    jmp     .Lzero_vec
.Lzero_scalar:
    testq   %r10, %r10
    je      .Lzero_done
    movq    $0, (%r11)
    addq    $8, %r11
    subq    $1, %r10
    jmp     .Lzero_scalar
.Lzero_done:

    # ---- Count: for each data element, increment its bin ----
    # rdi = n (remaining), rsi = advancing data pointer
.Lcount:
    testq   %rdi, %rdi
    je      .Ldone
    movq    (%rsi), %rax                # rax = data[i], in [0, nbins-1]
    addq    $1, (%r11,%rax,8)           # hist[data[i]]++
    addq    $8, %rsi
    subq    $1, %rdi
    jmp     .Lcount
.Ldone:
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
