    .text
    .globl  histogram
    .type   histogram, @function
histogram:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # If nbins is small, just do scalar clear loop
    movq    %rdx, %r8          # r8 = nbins
    movq    %rcx, %r9          # r9 = hist base

    # Clear hist using 32-byte vectors if possible
    testq   %r8, %r8
    jz      .done

    # Use 256-bit stores for clearing hist (nbins at least 1, but we do bulk)
    movq    %r8, %rax
    xorl    %r10d, %r10d       # index for clearing
    vpxor   %ymm0, %ymm0, %ymm0

.clear_loop:
    cmpq    %rax, %r10
    jge     .clear_done
    # If less than 4 longs left, do scalar
    movq    %rax, %r11
    subq    %r10, %r11
    cmpq    $4, %r11
    jl      .clear_scalar

    vmovdqu %ymm0, (%r9,%r10,8)
    addq    $4, %r10
    jmp     .clear_loop

.clear_scalar:
    cmpq    %rax, %r10
    jge     .clear_done
    movq    $0, (%r9,%r10,8)
    incq    %r10
    jmp     .clear_scalar

.clear_done:

    # Now process data array
    movq    %rdi, %r12         # r12 = n (counter)
    movq    %rsi, %r13         # r13 = data pointer
    movq    %rdx, %r14         # r14 = nbins
    movq    %rcx, %r15         # r15 = hist pointer

    xorl    %r11d, %r11d       # i = 0

.loop_data:
    cmpq    %r12, %r11
    jge     .finish

    movq    (%r13,%r11,8), %rax    # value = data[i]
    leaq    (%r15,%rax,8), %rbx    # &hist[value]
    incq    (%rbx)                 # hist[value]++

    incq    %r11
    jmp     .loop_data

.finish:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.done:
    # Should never get here since nbins >= 1, but just in case
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   histogram, .-histogram
