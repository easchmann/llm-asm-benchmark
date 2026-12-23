.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq   %rbx                    # save callee-saved register

    movq    %rdi, %r10              # r10 = n
    movq    %rsi, %r11              # r11 = sorted
    movq    %rdx, %r9               # r9  = q (counter)
    # rcx = keys (already in rcx)
    # r8  = idx  (already in r8)

outer_loop:
    movq    (%rcx), %rbx            # load current key into rbx
    addq    $8, %rcx                # advance keys pointer

    xorq    %rdi, %rdi              # low = 0
    movq    %r10, %rsi              # high = n

inner_loop:
    cmpq    %rsi, %rdi              # compare low and high (low - high)
    jge     done_inner              # if low >= high, exit

    # mid = low + (high - low) / 2  (avoids overflow)
    movq    %rsi, %rdx
    subq    %rdi, %rdx
    shrq    $1, %rdx
    addq    %rdi, %rdx              # rdx = mid

    movq    (%r11,%rdx,8), %rax     # rax = sorted[mid]
    cmpq    %rbx, %rax              # compare key with sorted[mid]
    jl      less                    # if sorted[mid] < key (signed)

    movq    %rdx, %rsi              # high = mid
    jmp     inner_loop

less:
    leaq    1(%rdx), %rdi           # low = mid + 1
    jmp     inner_loop

done_inner:
    movq    %rdi, (%r8)             # store result (low) into idx
    addq    $8, %r8                 # advance idx pointer

    decq    %r9                     # decrement q counter
    jnz     outer_loop              # process next key

    popq    %rbx                    # restore rbx
    ret
