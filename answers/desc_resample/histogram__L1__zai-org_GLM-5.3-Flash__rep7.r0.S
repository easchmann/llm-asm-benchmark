    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Uses only caller-saved / scratch registers plus r8-r11 (all caller-saved),
# so no callee-saved register needs to be preserved.

histogram:
    # Save arguments in scratch registers we will keep across the zeroing step.
    mov     %rdi, %r10              # r10 = n
    mov     %rsi, %r11              # r11 = data pointer
    mov     %rcx, %r8               # r8  = hist pointer

    # ---------------- zero hist[0 .. nbins-1] ----------------
    # Zero 32 bytes (4 longs) at a time with AVX2, then handle the
    # remainder with scalar quadword stores.
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    mov     %rdx, %rax              # rax = nbins
    mov     %r8, %rdi               # rdi = hist
    mov     %rax, %rcx
    shr     $2, %rcx                # number of 4-long chunks
    jz      .Lzero_tail
.Lzero_loop:
    vmovdqu %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jne     .Lzero_loop
.Lzero_tail:
    and     $3, %rax                # nbins mod 4
    jz      .Lzeroed
.Lzero_loop1:
    movq    $0, (%rdi)
    add     $8, %rdi
    dec     %rax
    jne     .Lzero_loop1
.Lzeroed:
    vzeroupper

    # ---------------- main accumulation loop ----------------
    # for i in 0..n-1:  hist[data[i]]++
    # Process 4 elements per iteration, then a scalar remainder loop.
    test    %r10, %r10
    jz      .Ldone

    mov     %r10, %rcx
    shr     $2, %rcx                # number of 4-element groups
    jz      .Ltail
.Lhist_loop4:
    mov     0(%r11), %rax
    incq    (%r8,%rax,8)
    mov     8(%r11), %rax
    incq    (%r8,%rax,8)
    mov     16(%r11), %rax
    incq    (%r8,%rax,8)
    mov     24(%r11), %rax
    incq    (%r8,%rax,8)
    add     $32, %r11               # advance data pointer by 4 longs
    dec     %rcx
    jne     .Lhist_loop4
.Ltail:
    and     $3, %r10                # n mod 4
    jz      .Ldone
.Lhist_loop1:
    mov     (%r11), %rax            # rax = data[i]
    incq    (%r8,%rax,8)            # hist[data[i]]++
    add     $8, %r11
    dec     %r10
    jne     .Lhist_loop1
.Ldone:
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
