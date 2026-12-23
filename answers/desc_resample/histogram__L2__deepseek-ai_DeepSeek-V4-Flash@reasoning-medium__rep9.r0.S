    .text
    .globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
histogram:
    # Save arguments in caller-saved regs (we don't call other functions)
    movq %rdi, %r8          # n
    movq %rsi, %r9          # data
    movq %rdx, %r10         # nbins
    movq %rcx, %r11         # hist base pointer

    # --- Initialize hist to zero ---
    movq %r10, %rcx         # current count = nbins
    movq %r11, %rax         # ptr = hist

    testq %rcx, %rcx
    jz   .Lzero_done

    # Zero in chunks of 4 longs (32 bytes) using AVX2
    movq %rcx, %rdx
    shrq $2, %rdx           # number of 32-byte chunks
    jz   .Lzero_rem
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec:
    vmovdqu %ymm0, (%rax)
    addq $32, %rax
    decq %rdx
    jnz  .Lzero_vec

.Lzero_rem:
    andq $3, %rcx           # remaining single longs
    jz   .Lzero_done
.Lzero_scalar:
    movq $0, (%rax)
    addq $8, %rax
    decq %rcx
    jnz  .Lzero_scalar
.Lzero_done:

    # --- Count occurrences ---
    movq %r8, %rcx          # i = n
    movq %r9, %rax          # data pointer

    # Process 4 elements per iteration
    movq %rcx, %rdx
    shrq $2, %rdx           # number of 4-element chunks
    jz   .Lcount_rem

.Lcount_loop4:
    movq (%rax), %rsi
    incq (%r11, %rsi, 8)
    movq 8(%rax), %rsi
    incq (%r11, %rsi, 8)
    movq 16(%rax), %rsi
    incq (%r11, %rsi, 8)
    movq 24(%rax), %rsi
    incq (%r11, %rsi, 8)
    addq $32, %rax
    decq %rdx
    jnz  .Lcount_loop4

.Lcount_rem:
    andq $3, %rcx           # remaining elements
    jz   .Lcount_done
.Lcount_loop1:
    movq (%rax), %rsi
    incq (%r11, %rsi, 8)
    addq $8, %rax
    decq %rcx
    jnz  .Lcount_loop1
.Lcount_done:

    vzeroupper              # clear upper parts of ymm registers
    ret
