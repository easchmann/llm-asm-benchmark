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
    movq    %rdi, %r8      # r8 = n
    movq    %rsi, %r9      # r9 = data
    movq    %rdx, %r10     # r10 = nbins
    movq    %rcx, %r11     # r11 = hist

    # Step 1: Clear hist[0..nbins-1]
    xorq    %rax, %rax     # rax = index
.clear_loop:
    cmpq    %rax, %r10     # compare index with nbins
    jge     .clear_done    # if index >= nbins, done
    movq    $0, (%r11, %rax, 8)  # hist[index] = 0
    incq    %rax
    jmp     .clear_loop
.clear_done:

    # Step 2: Count loop
    # for i from 0 to n-1: hist[data[i]]++
    xorq    %rax, %rax     # rax = i
.count_loop:
    cmpq    %rax, %r8      # i < n?
    jge     .done
    movq    (%r9, %rax, 8), %rbx   # rbx = data[i]
    incq    (%r11, %rbx, 8)        # hist[data[i]]++
    incq    %rax
    jmp     .count_loop
.done:
    ret

    .size histogram, .-histogram
