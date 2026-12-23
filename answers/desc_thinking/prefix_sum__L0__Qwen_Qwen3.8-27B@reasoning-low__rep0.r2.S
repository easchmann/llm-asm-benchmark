.text
.globl prefix_sum
.type prefix_sum, @function
.size prefix_sum, . - prefix_sum

prefix_sum:
    movq    %rdi, %rcx        # rcx = n
    movq    %rsi, %r8         # r8  = a
    movq    %rdx, %r9         # r9  = out
    xorq    %r10, %r10        # r10 = carry (running sum)

    # Number of full groups of 2
    movq    %rcx, %r11
    shrq    $1, %r11

main_loop:
    movdqu  (%r8), %xmm0                # load 2 int64 elements [a0, a1]
    movdqu  %xmm0, %xmm1
    psrldq  $8, %xmm1                   # shift right 8 bytes: [0, a0]
    paddq   %xmm1, %xmm0                # [a0, a0+a1]
    movq    %r10, %xmm1                 # load carry into low 64 bits
    punpcklqdq %xmm1, %xmm1             # broadcast carry: [carry, carry]
    paddq   %xmm1, %xmm0                # [carry+a0, carry+a0+a1]
    movdqu  %xmm0, (%r9)                # store 2 results
    movq    8(%r9), %r10                # new carry = out[1]
    addq    $16, %r8
    addq    $16, %r9
    subq    $2, %rcx
    decq    %r11
    jnz     main_loop

    # Scalar remainder (0 or 1 element)
.Lremainder_loop:
    testq   %rcx, %rcx
    jz      .Ldone
    movq    (%r8), %rax
    addq    %r10, %rax
    movq    %rax, (%r9)
    movq    %rax, %r10
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jmp     .Lremainder_loop

.Ldone:
    ret
