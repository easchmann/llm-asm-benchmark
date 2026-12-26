.text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Save arguments in caller-saved registers
    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = data
    movq    %rdx, %r10         # r10 = nbins
    movq    %rcx, %r11         # r11 = hist

    # Zero hist array using AVX2 (256-bit stores = 4 longs per iteration)
    vxorps  %ymm0, %ymm0, %ymm0      # ymm0 = 0
    movq    %r11, %rdi               # rdi = hist pointer
    movq    %r10, %rcx               # rcx = nbins
    shrq    $2, %rcx                 # rcx = nbins / 4
    jz      1f                       # skip vector loop if nbins < 4
0:
    vmovdqu %ymm0, (%rdi)            # store 4 zeros (unaligned)
    addq    $32, %rdi                # advance by 32 bytes
    decq    %rcx
    jnz     0b
1:
    # Handle remaining 0-3 elements
    andq    $3, %r10                 # r10 = nbins % 4
    jz      2f
0:
    movq    $0, (%rdi)               # zero one element
    addq    $8, %rdi
    decq    %r10
    jnz     0b

    # Histogram accumulation loop
2:
    movq    %r8, %rcx                # rcx = n
    testq   %rcx, %rcx
    jz      3f
0:
    movq    (%r9), %rax              # load data[i]
    addq    $8, %r9                  # advance data pointer
    incq    (%r11, %rax, 8)          # hist[data[i]]++
    decq    %rcx
    jnz     0b
3:
    ret
.size histogram, .-histogram
