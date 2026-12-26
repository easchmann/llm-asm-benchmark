/* x86-64 histogram implementation using AVX2 for zeroing */
.section .text
.globl histogram
.type histogram, @function
histogram:
    /* Save arguments in caller-saved registers */
    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # data
    movq    %rdx, %r8           # nbins
    movq    %rcx, %r9           # hist

    /* Zero-initialize hist array using AVX2 256-bit stores */
    vxorps  %ymm0, %ymm0, %ymm0 # zero vector
    xorq    %rax, %rax          # index = 0
    movq    %r9, %rdi           # hist base
    movq    %r8, %rcx           # nbins
    shrq    $2, %rcx            # number of 4-element chunks
    jz      .zero_remainder
.zero_loop:
    vmovdqu %ymm0, (%rdi,%rax,8) # store 4 zeros (unaligned)
    addq    $4, %rax
    decq    %rcx
    jnz     .zero_loop
.zero_remainder:
    movq    %r8, %rcx
    andq    $3, %rcx            # remaining bins (0-3)
    jz      .hist_loop
.zero_rem_loop:
    movq    $0, (%rdi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .zero_rem_loop

    /* Main histogram loop */
.hist_loop:
    movq    %r10, %rcx          # n
    testq   %rcx, %rcx
    jz      .done
    movq    %r11, %rdi          # data pointer
    movq    %r9, %rsi           # hist base
.loop:
    movq    (%rdi), %rax        # load data[i]
    addq    $8, %rdi            # advance data pointer
    incq    (%rsi,%rax,8)       # hist[data[i]]++
    decq    %rcx
    jnz     .loop

.done:
    vzeroupper                  # clean up AVX state
    ret
.size histogram, .-histogram
