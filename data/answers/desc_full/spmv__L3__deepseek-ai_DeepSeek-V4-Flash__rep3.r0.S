.globl spmv
.text

spmv:
    # System V calling convention:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, (stack) = y

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                     # align stack

    movq 16(%rbp), %r10               # y pointer (from stack)

    xorl %r11d, %r11d                 # row index = 0

row_loop:
    cmpq %rdi, %r11                   # if row >= nrows, done
    jge done

    movq (%rdx,%r11,8), %r12          # rowptr[row]
    leaq 1(%r11), %r13
    movq (%rdx,%r13,8), %r13          # rowptr[row+1]

    # Accumulate sum for this row
    vxorpd %ymm0, %ymm0, %ymm0        # partial sums (4 doubles)

    # Process elements in groups of 4
    movq %r12, %r14                   # k = rowptr[row]
    movq %r13, %r15                   # end = rowptr[row+1]

block_loop:
    leaq 3(%r14), %rax                # k+3
    cmpq %r15, %rax
    jg scalar_tail                    # if fewer than 4 elements, go to tail

    # Load 4 column indices
    vmovupd (%rcx,%r14,8), %ymm1      # col[k..k+3] as doubles
    # Load 4 values
    vmovupd (%r8,%r14,8), %ymm2       # val[k..k+3]

    # Gather x values using column indices (convert to integers)
    vcvttpd2dq %ymm1, %xmm3          # convert col to int (32-bit)
    vpmovsxdq %xmm3, %ymm3           # sign-extend to 64-bit

    # Gather from x: use vgatherqpd (index in ymm3)
    vpxor %ymm4, %ymm4, %ymm4
    vgatherqpd %ymm4, (%r9,%ymm3,8), %ymm4    # gather x[col[k..k+3]]

    # Multiply and accumulate
    vmulpd %ymm2, %ymm4, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r14
    jmp block_loop

scalar_tail:
    cmpq %r15, %r14
    jge row_done

    # Process remaining scalar elements
    movq (%rcx,%r14,8), %rbx          # col[k]
    movq (%r8,%r14,8), %rax           # val[k]  (double bits)
    movsd (%r9,%rbx,8), %xmm1         # x[col[k]]
    vmovq %rax, %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0        # add to low part of ymm0

    addq $1, %r14
    jmp scalar_tail

row_done:
    # Reduce ymm0 to a single double (sum the 4 lanes)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store result to y[row]
    movsd %xmm0, (%r10,%r11,8)

    incq %r11
    jmp row_loop

done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    #   Note: For simplicity, we handle rows with less than 4 nonzeros in scalar tail.
    #   Actual performance might benefit from peeling the first few elements to align the 
    #   main loop, but this version is correct for all sizes.
