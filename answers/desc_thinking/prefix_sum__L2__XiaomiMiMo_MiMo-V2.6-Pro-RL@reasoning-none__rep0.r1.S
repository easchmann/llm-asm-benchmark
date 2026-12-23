    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Registers:
    #   %rdi: n (long)
    #   %rsi: const long *a
    #   %rdx: long *out

    # Initialize running sum to zero (scalar register).
    xorq    %rcx, %rcx

    # Pointer walk registers; initialize to base pointers.
    movq    %rsi, %r8       # r8 = current &a[i]
    movq    %rdx, %r9       # r9 = current &out[i]

    # Loop counter register (index i).
    xorq    %rax, %rax

.loop_main:
    cmpq    %rdi, %rax
    jge     .done

    # out[i] = sum += a[i]
    addq    (%r8), %rcx
    movq    %rcx, (%r9)

    addq    $8, %r8
    addq    $8, %r9
    addq    $1, %rax

    jmp     .loop_main

.done:
    ret

    .size prefix_sum, .-prefix_sum
