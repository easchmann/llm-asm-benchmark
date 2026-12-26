/* 
 * prefix_sum: computes prefix sum of long array
 * void prefix_sum(long n, const long *a, long *out)
 * Uses AVX2 to process 4 longs per iteration.
 */
.text
.globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # running sum in r10
    xorq %r10, %r10               # s = 0

    # Compute number of 4-element blocks and remainder
    movq %rdi, %rax
    shrq $2, %rax                 # rax = n / 4
    movq %rdi, %r9
    andq $3, %r9                  # r9 = n % 4

    # If there are no full blocks, go to scalar handling
    testq %rax, %rax
    jz .Lscalar_remainder

    # Process blocks of 4 elements
    movq %rax, %r11               # r11 = block count
.Lvector_loop:
    # Load 4 longs from a[i..i+3]
    vmovdqu (%rsi), %ymm0

    # Intra-lane prefix: [a0, a0+a1, a2, a2+a3]
    vpsrldq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Extract carry (a0+a1) from low 128-bit lane (element 1)
    vpextrq $1, %xmm0, %r8

    # Build vector with carry only in the upper 128-bit lane:
    # [0, 0, carry, carry]
    vpbroadcastq %r8, %ymm2
    vpxor %ymm3, %ymm3, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm2   # lower dwords from ymm3 (0), upper from ymm2 (carry)

    # Add carry to upper lane to get full prefix for the block
    vpaddq %ymm2, %ymm0, %ymm0
    # Now ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Extract the sum of the original 4 elements (last element)
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %r8        # r8 = sum of block

    # Add running sum s to all elements of this block
    vpbroadcastq %r10, %ymm2
    vpaddq %ymm2, %ymm0, %ymm0

    # Store to out[i..i+3]
    vmovdqu %ymm0, (%rdx)

    # Update running sum
    addq %r8, %r10

    # Advance pointers by 4 longs (32 bytes)
    addq $32, %rsi
    addq $32, %rdx

    # Decrement block counter
    decq %r11
    jnz .Lvector_loop

.Lscalar_remainder:
    # Handle remaining elements (0 to 3)
    testq %r9, %r9
    jz .Ldone
    xorq %rcx, %rcx               # index i = 0
.Lscalar_loop:
    movq (%rsi,%rcx,8), %r11
    addq %r11, %r10
    movq %r10, (%rdx,%rcx,8)
    incq %rcx
    cmpq %r9, %rcx
    jl .Lscalar_loop

.Ldone:
    ret
