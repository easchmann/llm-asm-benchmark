.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move alpha and beta to callee-saved XMM registers to preserve them
    # Use xmm14 and xmm15 which are callee-saved in the SysV ABI
    vmovapd %xmm0, %xmm14    # alpha
    vmovapd %xmm1, %xmm15    # beta

    # Compute n % 4 and n - (n % 4) for vector loop count
    movq %rdi, %r11           # r11 = n
    andq $3, %r11             # r11 = n % 4
    movq %rdi, %r10
    subq %r11, %r10           # r10 = n - (n % 4)

    # Outer loop over i (0 .. n-1)
    xorl %r12d, %r12d         # i = 0
outer_loop:
    cmpq %rdi, %r12
    jge done_outer

    # Compute row offset: i * n (in elements)
    movq %r12, %r13
    imulq %rdi, %r13          # r13 = i * n

    # Initialize vector accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0   # tmp accumulator
    vxorpd %ymm1, %ymm1, %ymm1   # y accumulator

    # Inner vector loop (j = 0 .. n-(n%4)-1 step 4)
    xorl %r14d, %r14d         # j = 0
vector_loop:
    cmpq %r10, %r14
    jge after_vector

    # Compute element index = r13 + r14
    movq %r13, %rax
    addq %r14, %rax           # rax = i*n + j

    # Load A[rax*8], B[rax*8], x[j*8]
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmovupd (%r8,%r14,8), %ymm4

    # tmp += A * x
    vmulpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # y += B * x
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $4, %r14
    jmp vector_loop

after_vector:
    # Reduce %ymm0 and %ymm1 to scalars in %xmm8 and %xmm9
    # Reduce tmp
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0   # low 128 contains sum of 4
    vpshufd $0x4e, %xmm0, %xmm2  # swap 64-bit lanes
    vaddpd %xmm2, %xmm0, %xmm0   # low 64-bit contains sum of 4
    vmovapd %xmm0, %xmm8         # store tmp sum in %xmm8

    # Reduce y
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vpshufd $0x4e, %xmm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vmovapd %xmm1, %xmm9         # store y sum in %xmm9

    # Tail loop for remaining 0..3 elements
    cmpq $0, %r11
    je tail_done
    movq %r13, %rax
    addq %r10, %rax             # rax = i*n + (n - n%4)
    xorl %r14d, %r14d           # offset within tail loop
    # Use r15 = x_index = n - n%4
    movq %r10, %r15             # r15 = x_index = n - n%4
tail_loop:
    cmpq %r11, %r14
    jge tail_done

    # scalar loads
    movsd (%rsi,%rax,8), %xmm2   # A[i*n + j]
    movsd (%rdx,%rax,8), %xmm3   # B[i*n + j]
    movsd (%r8,%r15,8), %xmm4    # x[j]

    mulsd %xmm4, %xmm2
    mulsd %xmm4, %xmm3
    addsd %xmm2, %xmm8
    addsd %xmm3, %xmm9

    incq %rax
    incq %r15
    incq %r14
    jmp tail_loop
tail_done:

    # Store tmp[i]
    movq %r12, %rax
    imulq $8, %rax
    movsd %xmm8, (%rcx,%rax,1)   # tmp[i] = tmp_sum

    # Compute y[i] = alpha * tmp_sum + beta * y_sum
    # Use xmm14 for alpha and xmm15 for beta (preserved)
    vmulsd %xmm14, %xmm8, %xmm10  # alpha * tmp_sum
    vmulsd %xmm15, %xmm9, %xmm11  # beta * y_sum
    vaddsd %xmm11, %xmm10, %xmm12
    movsd %xmm12, (%r9,%rax,1)   # y[i]

    # Next i
    incq %r12
    jmp outer_loop

done_outer:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
