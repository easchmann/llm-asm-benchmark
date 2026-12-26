.text
.globl prefix_sum
.type prefix_sum, @function
.size prefix_sum, . - prefix_sum

prefix_sum:
    movq    %rdi, %rcx        # rcx = n
    movq    %rsi, %r8         # r8  = a
    movq    %rdx, %r9         # r9  = out
    xorq    %r10, %r10        # r10 = carry (running sum)

    # Number of full groups of 4
    movq    %rcx, %r11
    shrq    $2, %r11

main_loop:
    vmovdqu   (%r8), %ymm0                # load 4 int64 elements
    vmovdqu   %ymm0, %ymm1
    vpsrldq   $8, %ymm1, %ymm1           # shift right 8 bytes
    vpaddq    %ymm1, %ymm0, %ymm0        # prefix step 1
    vmovdqu   %ymm0, %ymm1
    vpsrldq   $16, %ymm1, %ymm1          # shift right 16 bytes
    vpaddq    %ymm1, %ymm0, %ymm0        # prefix step 2
    vpbroadcastq %r10, %ymm1             # broadcast carry-in
    vpaddq    %ymm1, %ymm0, %ymm0        # add carry to all lanes
    vmovdqu   %ymm0, (%r9)               # store 4 results
    movq      24(%r9), %r10              # new carry = last element
    addq      $32, %r8
    addq      $32, %r9
    subq      $4, %rcx
    decq      %r11
    jnz       main_loop

    # Scalar remainder (0-3 elements)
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
    vzeroupper
    ret
