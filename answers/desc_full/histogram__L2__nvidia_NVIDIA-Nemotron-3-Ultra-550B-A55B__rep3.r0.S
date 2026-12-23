.text
.globl histogram
.type histogram, @function

histogram:
    # Arguments:
    #   rdi = n (number of elements)
    #   rsi = data (const long*)
    #   rdx = nbins (number of bins)
    #   rcx = hist (long*)

    # Zero-initialize hist array using AVX (YMM registers)
    mov     %rcx, %r8            # r8 = hist pointer (will advance)
    mov     %rdx, %r9            # r9 = nbins
    vxorps  %ymm0, %ymm0, %ymm0  # ymm0 = 0
    mov     %r9, %rax
    shr     $2, %rax             # rax = nbins / 4 (number of YMM stores)
    jz      .Lzero_remainder
.Lzero_loop:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %rax
    jnz     .Lzero_loop
.Lzero_remainder:
    and     $3, %r9              # r9 = nbins % 4
    jz      .Lzero_done
.Lzero_scalar:
    movq    $0, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .Lzero_scalar
.Lzero_done:

    # Main counting loop
    mov     %rsi, %r8            # r8 = data pointer
    mov     %rdi, %r9            # r9 = n
    test    %r9, %r9
    jz      .Ldone
.Lcount_loop:
    cmp     $4, %r9
    jl      .Lcount_remainder

    # Process 4 elements per iteration
    mov     (%r8), %rax
    incq    (%rcx, %rax, 8)
    mov     8(%r8), %rax
    incq    (%rcx, %rax, 8)
    mov     16(%r8), %rax
    incq    (%rcx, %rax, 8)
    mov     24(%r8), %rax
    incq    (%rcx, %rax, 8)

    add     $32, %r8
    sub     $4, %r9
    jmp     .Lcount_loop

.Lcount_remainder:
    test    %r9, %r9
    jz      .Ldone
    mov     (%r8), %rax
    incq    (%rcx, %rax, 8)
    add     $8, %r8
    dec     %r9
    jmp     .Lcount_remainder

.Ldone:
    vzeroupper
    ret

.size histogram, .-histogram
