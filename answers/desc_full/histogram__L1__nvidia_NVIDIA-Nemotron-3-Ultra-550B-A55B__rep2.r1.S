.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments:
    # RDI = n
    # RSI = data
    # RDX = nbins
    # RCX = hist

    # Save hist pointer in R8 (caller-saved)
    mov     %rcx, %r8
    # Save nbins in R9
    mov     %rdx, %r9

    # Zero-initialize hist array (scalar, simple and safe)
    test    %r9, %r9
    jz      1f                      # nbins == 0 (but spec says nbins >= 1)
    xor     %rax, %rax              # zero value
    xor     %rdx, %rdx              # index = 0
2:  mov     %rax, (%r8, %rdx, 8)   # hist[index] = 0
    inc     %rdx
    cmp     %r9, %rdx
    jne     2b

    # Main histogram loop
1:  mov     %rdi, %r10              # R10 = n (loop counter)
    test    %r10, %r10
    jz      5f                      # Exit if n == 0 (though n >= 1 per spec)

    # Unrolled loop (4 iterations)
3:  cmp     $3, %r10
    jb      4f                      # Jump to remainder loop if < 4 left

    mov     (%rsi), %rax            # Load data[i]
    incq    (%r8, %rax, 8)          # hist[data[i]]++
    mov     8(%rsi), %rax           # Load data[i+1]
    incq    (%r8, %rax, 8)          # hist[data[i+1]]++
    mov     16(%rsi), %rax          # Load data[i+2]
    incq    (%r8, %rax, 8)          # hist[data[i+2]]++
    mov     24(%rsi), %rax          # Load data[i+3]
    incq    (%r8, %rax, 8)          # hist[data[i+3]]++

    add     $32, %rsi               # Advance data pointer by 4 elements
    sub     $4, %r10                # Decrement counter by 4
    jmp     3b

    # Remainder loop (1-3 iterations)
4:  test    %r10, %r10
    jz      5f
    mov     (%rsi), %rax
    incq    (%r8, %rax, 8)
    add     $8, %rsi
    dec     %r10
    jnz     4b

5:  ret
.size histogram, .-histogram
