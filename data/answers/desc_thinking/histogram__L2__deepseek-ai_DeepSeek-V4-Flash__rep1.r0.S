.globl histogram
.text

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero out histogram
    xor eax, eax
    xor r8, r8           # bin index
    
    # Vector zero
    vpxor ymm0, ymm0, ymm0
    
    # Zero in chunks of 8 longs
    mov r9, rdx
    shr r9, 3            # r9 = nbins / 8
    # Clear full vectors first
    xor r10, r10
clear_vec:
    cmp r10, r9
    jge clear_remainder
    vmovdqu [rcx + r10*8], ymm0
    inc r10
    jmp clear_vec
    
clear_remainder:
    # Clear remaining bins (0-7)
    mov r11, rdx
    and r11, 7           # r11 = nbins % 8
    xor r10, r10
clear_small:
    cmp r10, r11
    jge start_counting
    movq [rcx + (r9*8 + r10)*8], rax
    inc r10
    jmp clear_small

start_counting:
    # Counting loop
    xor r8, r8           # i = 0
count_loop:
    cmp r8, rdi
    jge done
    mov r10, [rsi + r8*8]  # data[i]
    incq [rcx + r10*8]     # hist[data[i]]++
    inc r8
    jmp count_loop

done:
    ret
