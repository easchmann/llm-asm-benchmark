.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12

    # rdi = n, rsi = a, rdx = out
    # rbx will hold running sum (start at 0)
    xorl %ebx, %ebx

    # Compute vector_count = n / 4, remainder = n % 4
    movq %rdi, %rcx           # rcx = n
    shrq $2, %rcx             # rcx = n/4 (vector count)
    movq %rdi, %r8            # r8 = n
    andq $3, %r8              # r8 = n%4 (remainder)

    # If vector_count == 0, jump to scalar loop
    testq %rcx, %rcx
    jz .Lscalar_start

    # Prepare pointer for vector loop
    movq %rsi, %r9            # r9 = a
    movq %rdx, %r10           # r10 = out
    xorl %r11d, %r11d         # r11 = vector iteration index (0..vector_count-1)

.Lvector_loop:
    # Load 4 longs from a[4*i] into ymm0
    vmovdqu (%r9,%r11,8), %ymm0   # in bytes: offset = r11*8 (but we want 32-byte stride -> use 4*i)

    # Compute running prefix sums inside vector (group of 4)
    vpermq $0x39, %ymm0, %ymm1    # ymm1 = [v1, v2, v3, v0]
    vpaddq %ymm1, %ymm0, %ymm0    # ymm0 = [v0, v0+v1, v1+v2, v2+v3]
    vpermq $0x4e, %ymm0, %ymm1    # ymm1 = [v1+v2, v2+v3, v0, v0+v1]
    vpaddq %ymm1, %ymm0, %ymm0    # ymm0 = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add scalar running sum (rbx) to all lanes
    vmovq %rbx, %xmm2
    vpbroadcastq %xmm2, %ymm2     # ymm2 = [s, s, s, s]
    vpaddq %ymm2, %ymm0, %ymm0    # ymm0 = [s+v0, s+v0+v1, s+v0+v1+v2, s+v0+v1+v2+v3]

    # Store result to out[4*i .. 4*i+3]
    vmovdqu %ymm0, (%r10,%r11,8)

    # Update scalar running sum: add last element of group
    vextracti128 $1, %ymm0, %xmm3      # xmm3 = high 128 bits (elements 2 and 3)
    vpextrq $1, %xmm3, %rax             # rax = group_total (last element)
    addq %rax, %rbx

    # Increment pointer by 32 bytes (4 longs)
    addq $4, %r11
    decq %rcx
    jnz .Lvector_loop

    # Scalar remainder loop
.Lscalar_start:
    # r8 = remainder count (0..3)
    testq %r8, %r8
    jz .Ldone

    # Compute base index = 4*vector_count
    # vector_count originally in rcx, but we've destroyed it; recompute
    movq %rdi, %rcx
    andq $-4, %rcx            # rcx = 4*(n/4)
    xorl %r12d, %r12d         # r12 = loop index for remainder

.Lscalar_loop:
    # index = base + r12
    leaq (%rcx,%r12), %rax
    movq (%rsi,%rax,8), %r13   # load a[index]
    addq %r13, %rbx            # s += a[index]
    movq %rbx, (%rdx,%rax,8)   # out[index] = s
    incq %r12
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
