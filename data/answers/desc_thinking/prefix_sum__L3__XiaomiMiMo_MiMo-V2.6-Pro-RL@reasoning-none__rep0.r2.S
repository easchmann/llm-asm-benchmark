.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # System V AMD64 calling convention:
    #   %rdi = n  (n >= 1)
    #   %rsi = a
    #   %rdx = out
    #
    # a and out hold n 64-bit signed longs and do not overlap.

    movq %rdx, %r8                 # r8 -> out
    xorq %rcx, %rcx                # rcx -> element index i
    vpxor %ymm2, %ymm2, %ymm2      # broadcast running total (init 0)

.Lvector_loop:
    cmpq $4, %rdi
    jl .Lvec_to_scalar

    # Load 4 consecutive qwords starting at a[i]
    vmovdqu (%rsi, %rcx, 8), %ymm4    # ymm4 = [x0, x1, x2, x3]

    # Step 1: intra-128-bit-lane pair prefix
    #   each lane [x, y] becomes [x, x+y]
    vpslldq $8, %ymm4, %ymm5          # shift left 8 bytes (towards higher address)
    vpaddq  %ymm4, %ymm5, %ymm4       # ymm4 = [x0, x0+x1, x2, x2+x3]

    # Step 2: propagate lane-0 total (element 1) into lane 1 (elements 2..3)
    vpermq      $0x55, %ymm4, %ymm5   # broadcast element 1 (a0+a1) to all 4
    vextracti128 $1,   %ymm4, %xmm6   # xmm6 = [elem2, elem3]
    vpaddq      %xmm5, %xmm6, %xmm6   # add lane-0 total to lane-1
    vinserti128 $1,   %xmm6, %ymm4, %ymm4  # replace upper 128 bits
    # ymm4 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    # Step 3: fold in globally accumulated running total
    vpaddq %ymm2, %ymm4, %ymm4

    # Store the 4 results
    vmovdqu %ymm4, (%r8, %rcx, 8)

    # Step 4: update running total; broadcast element 3 (last of the 4)
    vpermq $0xFF, %ymm4, %ymm2

    addq $4, %rcx
    subq $4, %rdi
    jmp .Lvector_loop

.Lvec_to_scalar:
    vmovq %xmm2, %rax                # rax = running total (ymm2 is broadcast)
    jmp .Lscalar_loop

.Lscalar_loop:
    testq %rdi, %rdi
    jz .Ldone
    movq (%rsi, %rcx, 8), %r9
    addq %r9, %rax
    movq %rax, (%r8, %rcx, 8)
    addq $1, %rcx
    subq $1, %rdi
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
