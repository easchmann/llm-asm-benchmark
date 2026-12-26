.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero out the histogram array
    vpxor   %ymm0, %ymm0, %ymm0          # zero ymm0
    mov     %rdx, %r8                    # nbins
    mov     %rcx, %r10                   # hist pointer
    shr     $2, %r8                      # number of 4-element chunks
    jz      .Lzero_rem
    .p2align 4
.Lzero_vec:
    vmovdqu %ymm0, (%r10)
    add     $32, %r10
    dec     %r8
    jnz     .Lzero_vec
.Lzero_rem:
    and     $3, %rdx                     # remainder bins
    jz      .Lmain
    xor     %rax, %rax
    mov     %rdx, %r8
.Lzero_scalar:
    mov     %rax, (%r10)
    add     $8, %r10
    dec     %r8
    jnz     .Lzero_scalar

    # Main histogram loop
.Lmain:
    mov     %rdi, %r8                    # n
    mov     %rsi, %r9                    # data pointer
    mov     %rcx, %r10                   # hist base
    mov     %r8, %r11
    shr     $2, %r11                     # n/4
    jz      .Lscalar
    .p2align 4
.Lvector:
    mov     (%r9), %rax
    incq    0(%r10, %rax, 8)
    mov     8(%r9), %rax
    incq    0(%r10, %rax, 8)
    mov     16(%r9), %rax
    incq    0(%r10, %rax, 8)
    mov     24(%r9), %rax
    incq    0(%r10, %rax, 8)
    add     $32, %r9
    dec     %r11
    jnz     .Lvector
.Lscalar:
    and     $3, %r8                      # remainder elements
    jz      .Ldone
    mov     %r8, %r11
.Lscalar_loop:
    mov     (%r9), %rax
    incq    0(%r10, %rax, 8)
    add     $8, %r9
    dec     %r11
    jnz     .Lscalar_loop
.Ldone:
    vzeroupper
    ret
.size histogram, .-histogram
