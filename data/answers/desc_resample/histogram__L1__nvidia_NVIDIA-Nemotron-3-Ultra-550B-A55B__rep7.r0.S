.section .text
.globl histogram
.type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero out hist array using AVX2 (256-bit stores, 4 longs per iteration)
    vxorps  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rcx, %r8                    # r8 = hist pointer
    mov     %rdx, %r9                    # r9 = nbins
    shr     $2, %r9                      # r9 = nbins / 4 (number of ymm stores)
    xor     %rax, %rax                   # rax = index (in units of 4 longs)

    test    %r9, %r9
    jz      .zero_remainder

.zero_loop:
    vmovdqu %ymm0, (%r8, %rax, 32)       # store 32 bytes (4 longs)
    inc     %rax
    dec     %r9
    jnz     .zero_loop

.zero_remainder:
    and     $3, %rdx                     # rdx = nbins % 4
    jz      .histogram_loop
    lea     (%r8, %rax, 32), %r8         # advance pointer to remainder start

.zero_rem_loop:
    movq    $0, (%r8)
    add     $8, %r8
    dec     %rdx
    jnz     .zero_rem_loop

# Histogram computation: scalar loop over data
.histogram_loop:
    test    %rdi, %rdi
    jz      .done
    xor     %rax, %rax                   # rax = i = 0

.hist_loop:
    mov     (%rsi, %rax, 8), %r8         # r8 = data[i]
    incq    (%rcx, %r8, 8)               # hist[data[i]]++
    inc     %rax
    cmp     %rdi, %rax
    jne     .hist_loop

.done:
    vzeroupper                           # clean up AVX state
    ret

.size histogram, .-histogram
