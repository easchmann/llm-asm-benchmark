.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (number of elements, >= 1)
    #   %rsi = a (input array pointer)
    #   %rdx = out (output array pointer)
    #
    # Register assignment:
    #   %rax = element counter (remaining)
    #   %rcx = main loop counter (chunks of 4)
    #   %r8  = current input pointer (a)
    #   %r9  = current output pointer (out)
    #   %r10 = running prefix sum (accumulator)
    #   %r11 = temporary load register

    movq    %rdi, %rax            # %rax = n
    testq   %rax, %rax
    jz      .Lreturn              # n >= 1 per spec, but handle 0 safely

    movq    %rsi, %r8             # %r8 = a
    movq    %rdx, %r9             # %r9 = out

    # Process first element to initialize running sum
    movq    (%r8), %r10           # %r10 = a[0]
    movq    %r10, (%r9)           # out[0] = a[0]

    addq    $8, %r8               # advance input pointer
    addq    $8, %r9               # advance output pointer
    decq    %rax                  # decrement count (processed 1)
    jz      .Lreturn              # if n==1, done

    # Main loop: process 4 elements per iteration
    movq    %rax, %rcx
    shrq    $2, %rcx              # %rcx = (n-1) / 4
    jz      .Ltail                # if less than 4 remaining, jump to tail

    .p2align 4
.Lloop4:
    # Element 1
    movq    (%r8), %r11
    addq    %r11, %r10
    movq    %r10, (%r9)

    # Element 2
    movq    8(%r8), %r11
    addq    %r11, %r10
    movq    %r10, 8(%r9)

    # Element 3
    movq    16(%r8), %r11
    addq    %r11, %r10
    movq    %r10, 16(%r9)

    # Element 4
    movq    24(%r8), %r11
    addq    %r11, %r10
    movq    %r10, 24(%r9)

    addq    $32, %r8              # advance input by 4*8
    addq    $32, %r9              # advance output by 4*8
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    # Process remaining 0-3 elements
    andq    $3, %rax              # %rax = (n-1) % 4
    jz      .Lreturn

.Ltail_loop:
    movq    (%r8), %r11
    addq    %r11, %r10
    movq    %r10, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rax
    jnz     .Ltail_loop

.Lreturn:
    ret

.size prefix_sum, .-prefix_sum
