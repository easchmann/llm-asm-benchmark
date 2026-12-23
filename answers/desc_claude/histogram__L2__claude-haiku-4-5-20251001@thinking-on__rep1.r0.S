.section .text
.globl histogram
histogram:
    # %rdi = n (number of elements in data)
    # %rsi = data (pointer to input array)
    # %rdx = nbins (number of histogram bins)
    # %rcx = hist (pointer to output histogram array)
    
    # Initialize histogram to 0
    xor %r8, %r8                # i = 0
    
.L_clear:
    cmp %rdx, %r8               # if i >= nbins
    jge .L_count_start
    movq $0, (%rcx, %r8, 8)     # hist[i] = 0
    inc %r8
    jmp .L_clear
    
.L_count_start:
    # Count occurrences in data array
    xor %r8, %r8                # i = 0
    
.L_count:
    cmp %rdi, %r8               # if i >= n
    jge .L_end
    
    movq (%rsi, %r8, 8), %r9    # r9 = data[i]
    addq $1, (%rcx, %r9, 8)     # hist[data[i]]++
    
    inc %r8
    jmp .L_count
    
.L_end:
    ret
