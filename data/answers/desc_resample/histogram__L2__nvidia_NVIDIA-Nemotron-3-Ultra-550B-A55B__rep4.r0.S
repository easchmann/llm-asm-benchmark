.section .text
.globl histogram
.type histogram, @function
histogram:
    # Zero hist array (rcx = hist, rdx = nbins)
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rdx, %r8                    # r8 = nbins
    shr     $2, %r8                      # r8 = nbins / 4 (number of 256-bit stores)
    mov     %rcx, %r9                    # r9 = hist pointer
    test    %r8, %r8
    jz      1f                           # if nbins < 4, skip vector zeroing
0:  vmovdqu %ymm0, (%r9)                 # store 4 zeros (32 bytes)
    add     $32, %r9
    dec     %r8
    jnz     0b
1:  mov     %rdx, %r8                    # r8 = nbins
    and     $3, %r8                      # r8 = nbins % 4
    test    %r8, %r8
    jz      2f                           # if no remainder, skip
    xor     %rax, %rax                   # rax = 0
0:  mov     %rax, (%r9)                  # store zero
    add     $8, %r9
    dec     %r8
    jnz     0b

    # Count occurrences (rdi = n, rsi = data, rcx = hist)
2:  mov     %rdi, %r8                    # r8 = n
    shr     $2, %r8                      # r8 = n / 4
    test    %r8, %r8
    jz      3f                           # if n < 4, skip unrolled loop
0:  mov     (%rsi), %rax                 # data[0]
    mov     8(%rsi), %r9                 # data[1]
    mov     16(%rsi), %r10               # data[2]
    mov     24(%rsi), %r11               # data[3]
    incq    (%rcx, %rax, 8)              # hist[data[0]]++
    incq    (%rcx, %r9, 8)               # hist[data[1]]++
    incq    (%rcx, %r10, 8)              # hist[data[2]]++
    incq    (%rcx, %r11, 8)              # hist[data[3]]++
    add     $32, %rsi
    dec     %r8
    jnz     0b

3:  mov     %rdi, %r8                    # r8 = n
    and     $3, %r8                      # r8 = n % 4
    test    %r8, %r8
    jz      4f                           # if no remainder, done
0:  mov     (%rsi), %rax                 # data[i]
    incq    (%rcx, %rax, 8)              # hist[data[i]]++
    add     $8, %rsi
    dec     %r8
    jnz     0b

4:  vzeroupper
    ret
.size histogram, .-histogram
