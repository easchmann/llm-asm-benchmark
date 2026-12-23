.globl histogram
.type histogram, @function
histogram:
    # Zero-initialize hist array using AVX2 (256-bit stores)
    vxorps  %ymm0, %ymm0, %ymm0          # ymm0 = 0

    mov     %rdx, %r8                    # r8 = nbins
    mov     %rcx, %r9                    # r9 = hist pointer
    shr     $2, %r8                      # r8 = nbins / 4 (number of 256-bit chunks)
    jz      .Linit_remainder

.Linit_vector:
    vmovdqu %ymm0, (%r9)                 # store 4 zeros
    add     $32, %r9                     # advance pointer by 32 bytes (4 longs)
    dec     %r8
    jnz     .Linit_vector

.Linit_remainder:
    mov     %rdx, %r8                    # r8 = nbins
    and     $3, %r8                      # r8 = nbins % 4
    jz      .Lhist_start

    # Scalar initialization for the last 1-3 elements
    mov     %rdx, %r10
    sub     %r8, %r10                    # r10 = nbins - remainder (start index of remainder)
    xor     %rax, %rax
.Linit_scalar:
    mov     %rax, (%rcx, %r10, 8)        # hist[r10] = 0
    inc     %r10
    dec     %r8
    jnz     .Linit_scalar

.Lhist_start:
    # Histogram computation (scalar loop with unrolling by 4)
    mov     %rdi, %r8                    # r8 = n
    mov     %rsi, %r9                    # r9 = data pointer
    mov     %rcx, %r10                   # r10 = hist pointer

    mov     %r8, %rax
    shr     $2, %rax                     # rax = n / 4
    jz      .Lhist_remainder

.Lhist_vector:
    # Process 4 elements per iteration
    mov     (%r9), %r11
    incq    (%r10, %r11, 8)
    mov     8(%r9), %r11
    incq    (%r10, %r11, 8)
    mov     16(%r9), %r11
    incq    (%r10, %r11, 8)
    mov     24(%r9), %r11
    incq    (%r10, %r11, 8)
    add     $32, %r9                     # advance data pointer by 4 elements
    dec     %rax
    jnz     .Lhist_vector

.Lhist_remainder:
    and     $3, %r8                      # r8 = n % 4
    jz      .Ldone

.Lhist_scalar:
    mov     (%r9), %r11
    incq    (%r10, %r11, 8)
    add     $8, %r9
    dec     %r8
    jnz     .Lhist_scalar

.Ldone:
    vzeroupper                           # Avoid AVX-SSE transition penalty
    ret
.size histogram, .-histogram
