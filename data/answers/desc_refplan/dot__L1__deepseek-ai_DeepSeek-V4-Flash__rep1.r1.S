.text
.globl dot
.type dot, @function
dot:
    # System V: n in rdi, x in rsi, y in rdx

    # Compute n & -4 for vector loop bound
    mov %rdi, %rax              # rax = n
    and $~3, %rax               # rax = n - (n % 4)

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0.0 (4 lanes)

    # Vector loop
    xor %ecx, %ecx              # i = 0 (index for vector loop)
    test %rax, %rax
    jz  .L_vector_done
.L_vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1 # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    add $4, %ecx                # i += 4
    cmp %rax, %rcx
    jl  .L_vector_loop
.L_vector_done:

    # Reduce ymm0 to xmm0 (horizontal sum)
    vextractf128 $1, %ymm0, %xmm1    # get upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0       # add upper to lower
    vunpckhpd %xmm0, %xmm0, %xmm1    # extract high 64-bit lane
    vaddsd %xmm1, %xmm0, %xmm0       # add to low lane

    # Scalar tail: process remaining elements from rcx to n-1
    cmp %rcx, %rdi               # compare current index (rcx) with n
    jle .L_done                  # if index >= n, done

.L_scalar_loop:
    movsd (%rsi,%rcx,8), %xmm1   # load x[i]
    mulsd (%rdx,%rcx,8), %xmm1   # multiply by y[i]
    addsd %xmm1, %xmm0           # add to result
    inc %rcx                     # i++
    cmp %rdi, %rcx
    jl  .L_scalar_loop

.L_done:
    vzeroupper                   # clear upper YMM state
    ret
.size dot, .-dot
