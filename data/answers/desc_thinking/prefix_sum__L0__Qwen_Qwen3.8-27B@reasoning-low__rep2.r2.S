    .text
    .globl prefix_sum
    .type prefix_sum, @function
    .size prefix_sum, . - prefix_sum

prefix_sum:
    movq    %rdi, %rax        # rax = n
    movq    %rsi, %rcx        # rcx = a (input array)
    movq    %rdx, %r8         # r8  = out (output array)
    xorq    %r9, %r9          # r9  = running sum s = 0

    # Split n into main loop (multiple of 8) and tail
    movq    %rax, %r10
    andq    $7, %r10          # r10 = n % 8 (tail count)
    shrq    $3, %rax          # rax = n / 8 (main loop iterations)

.Lmain:
    jz      .Ltail
    addq    (%rcx), %r9
    movq    %r9, (%r8)
    addq    8(%rcx), %r9
    movq    %r9, 8(%r8)
    addq    16(%rcx), %r9
    movq    %r9, 16(%r8)
    addq    24(%rcx), %r9
    movq    %r9, 24(%r8)
    addq    32(%rcx), %r9
    movq    %r9, 32(%r8)
    addq    40(%rcx), %r9
    movq    %r9, 40(%r8)
    addq    48(%rcx), %r9
    movq    %r9, 48(%r8)
    addq    56(%rcx), %r9
    movq    %r9, 56(%r8)
    addq    $64, %rcx
    addq    $64, %r8
    decq    %rax
    jmp     .Lmain

.Ltail:
    testq   %r10, %r10
    jz      .Ldone
.Ltail_loop:
    addq    (%rcx), %r9
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r10
    jnz     .Ltail_loop

.Ldone:
    ret
