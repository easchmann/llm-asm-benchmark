    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save parameters to caller-saved registers
    mov     r8, rdi         # r8 = n
    mov     r9, rsi         # r9 = data
    mov     r10, rdx        # r10 = nbins
    mov     r11, rcx        # r11 = hist

    # Step 1: Clear hist[0..nbins-1]
    xor     rax, rax        # rax = index
.clear_loop:
    cmp     rax, r10        # compare index with nbins
    jge     .clear_done     # if index >= nbins, done
    movq    $0, (r11, rax, 8)  # hist[index] = 0
    inc     rax
    jmp     .clear_loop
.clear_done:

    # Step 2: Count loop
    # for i from 0 to n-1: hist[data[i]]++
    xor     rax, rax        # rax = i
.count_loop:
    cmp     rax, r8         # i < n?
    jge     .done
    mov     (r9, rax, 8), rbx   # rbx = data[i]
    incq    (r11, rbx, 8)       # hist[data[i]]++
    inc     rax
    jmp     .count_loop
.done:
    ret

    .size histogram, .-histogram
