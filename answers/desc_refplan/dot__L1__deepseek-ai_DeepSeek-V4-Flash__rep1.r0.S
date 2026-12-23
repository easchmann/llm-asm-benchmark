.text
.globl dot
.type dot, @function
dot:
    # System V: n in rdi, x in rsi, y in rdx
    xor %eax, %eax              # clear eax (will hold n & -4)
    mov %edi, %ecx              # ecx = n (as loop counter for scalar tail)

    # Compute n & -4 for vector loop bound
    mov %rdi, %rax              # rax = n
    and $~3, %rax               # rax = n - (n % 4)

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0.0 (4 lanes)

    # Vector loop
    xor %r8d, %r8d              # i = 0 (index for vector loop)
    test %rax, %rax
    jz  .L_vector_done
.L_vector_loop:
    vmovupd (%rsi,%r8,8), %ymm1 # load x[i..i+3]
    vmulpd  (%rdx,%r8,8), %ymm1, %ymm1 # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    add $4, %r8d                # i += 4
    cmp %rax, %r8d
    jl  .L_vector_loop
.L_vector_done:

    # Reduce ymm0 to xmm0 (horizontal sum)
    vextractf128 $1, %ymm0, %xmm1    # get upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       # add upper to lower
    vunpckhpd %xmm0, %xmm0, %xmm1    # extract high 64-bit lane
    vaddsd %xmm1, %xmm0, %xmm0       # add to low lane

    # Scalar tail: process remaining elements from r8d to n-1
    cmpq %r8, %rdi               # compare r8d (current index) with n
    jle .L_done                  # if index >= n, done

.L_scalar_loop:
    movsd (%rsi,%r8,8), %xmm1    # load x[i]
    mulsd (%rdx,%r8,8), %xmm1    # multiply by y[i]
    addsd %xmm1, %xmm0           # add to result
    inc %r8d                     # i++
    cmp %rdi, %r8d
    jl  .L_scalar_loop

.L_done:
    vzeroupper                   # clear upper YMM state
    ret
.size dot, .-dot
