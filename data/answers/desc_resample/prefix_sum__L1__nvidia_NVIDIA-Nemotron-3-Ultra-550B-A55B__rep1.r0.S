.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n, rsi = a, rdx = out
    # System V AMD64 ABI: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 caller-saved
    # ymm0-ymm15 caller-saved

    xorq    %rcx, %rcx            # running sum = 0
    movq    %rdi, %rax            # n
    shrq    $2, %rax              # n / 4 (number of 4-element blocks)
    je      .Lremainder           # if n < 4, skip vector loop

    # Generate mask [0, 0, -1, -1] in %ymm3 for cross-lane fixup
    vpcmpeqq %ymm3, %ymm3, %ymm3  # all -1
    vperm2i128 $0x12, %ymm3, %ymm3, %ymm3  # [zero, high_lane] -> [0,0,-1,-1]

    .align 16
.Lloop4:
    vmovdqu (%rsi), %ymm0         # load 4 elements (unaligned)

    # Inclusive scan within 128-bit lanes (2 elements per lane)
    vpsrldq $8, %ymm0, %ymm1      # shift right 8 bytes per lane: [0, a0, 0, a2]
    vpaddq  %ymm0, %ymm1, %ymm1   # add: [a0, a0+a1, a2, a2+a3]

    # Cross-lane fix: add lane0_sum (a0+a1) to lane1 elements
    vpermq  $0x55, %ymm1, %ymm2   # broadcast qword 1 (a0+a1) to all lanes
    vpand   %ymm3, %ymm2, %ymm2   # mask: keep only high lane [0, 0, a0+a1, a0+a1]
    vpaddq  %ymm2, %ymm1, %ymm1   # local scan done: [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum
    vpbroadcastq %rcx, %ymm4      # broadcast running sum to all lanes
    vpaddq  %ymm4, %ymm1, %ymm1   # add running sum

    vmovdqu %ymm1, (%rdx)         # store 4 results

    # Update running sum with last element of block (qword 3)
    vextracti128 $1, %ymm1, %xmm1 # extract high 128 bits (q2, q3)
    vpextrq  $1, %xmm1, %rax      # extract qword 1 (q3) to rax
    addq    %rax, %rcx            # running_sum += last_element

    addq    $32, %rsi             # advance src pointer (4 * 8)
    addq    $32, %rdx             # advance dst pointer
    decq    %rax
    jne     .loop4

.Lremainder:
    movq    %rdi, %r8             # n
    andq    $3, %r8               # n % 4
    je      .Ldone

    .align 4
.Lscalar:
    movq    (%rsi), %r9           # load element
    addq    %r9, %rcx             # running_sum += element
    movq    %rcx, (%rdx)          # store prefix sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
