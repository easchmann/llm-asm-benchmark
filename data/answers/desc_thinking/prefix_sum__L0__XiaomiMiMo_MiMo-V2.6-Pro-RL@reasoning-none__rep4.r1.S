    .text
    .globl prefix_sum
prefix_sum:
    // Arguments: %rdi = n, %rsi = a, %rdx = out
    
    // Initialize registers
    movq    %rdi, %rcx          // Loop counter: rcx = n
    xorq    %rax, %rax          // Scalar accumulator: rax = 0

.loop:
    addq    (%rsi), %rax        // rax += a[i]
    movq    %rax, (%rdx)        // out[i] = rax
    addq    $8, %rsi            // a++
    addq    $8, %rdx            // out++
    decq    %rcx                // n--
    jnz     .loop               // loop if n != 0

    ret
