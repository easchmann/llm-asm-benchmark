.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
.Louter_loop:
    testq   %rdx, %rdx          # Check if q == 0
    jz      .Lend               # If zero, exit

    movq    (%rcx), %r10        # Load current key into r10
    xorq    %r11, %r11          # lo = 0
    movq    %rdi, %rax          # hi = n

.Linner_loop:
    cmpq    %r11, %rax          # Compare lo and hi
    jge     .Linner_done        # If lo >= hi, break

    movq    %r11, %r9           # mid = lo
    addq    %rax, %r9           # mid += hi
    shrq    $1, %r9             # mid >>= 1 (mid = (lo + hi) / 2)

    cmpq    %r10, (%rsi,%r9,8)  # Compare sorted[mid] with key (signed)
    jl      .Lless              # If sorted[mid] < key, jump

    movq    %r9, %rax           # hi = mid
    jmp     .Linner_loop

.Lless:
    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Linner_loop

.Linner_done:
    movq    %r11, (%r8)         # Store result (lo) to idx

    addq    $8, %rcx            # Advance keys pointer
    addq    $8, %r8             # Advance idx pointer
    decq    %rdx                # Decrement remaining keys count
    jmp     .Louter_loop

.Lend:
    ret

.size lower_bound, .-lower_bound
