    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    
    # Broadcast scalar a into all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Pointer advance: we process 4 doubles per iteration
    mov     %rsi, %rax          # save x pointer (we'll use rsi for loop)
    mov     %rdx, %rcx          # save y pointer (use rdx for loop)

    # Determine loop count: n / 4
    mov     %rdi, %r8           # r8 = n
    shr     $2, %r8             # r8 = n / 4 (number of full vector iterations)

    # Main loop for full 4-element blocks
    test    %r8, %r8
    je      .Ltail              # if no full blocks, skip loop

    xor     %r9d, %r9d          # loop index (i = 0)
.Lloop:
    vmovupd (%rsi,%r9,8), %ymm1   # load 4 doubles from x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1   # multiply by a
    vmovupd (%rdx,%r9,8), %ymm2   # load 4 doubles from y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1   # add y
    vmovupd %ymm1, (%rdx,%r9,8)   # store back to y

    add     $4, %r9               # advance index by 4
    dec     %r8
    jne     .Lloop

.Ltail:
    # Handle remaining n % 4 elements
    mov     %rdi, %r8
    and     $3, %r8               # r8 = n % 4
    test    %r8, %r8
    je      .Ldone

    # Compute byte offset for the tail start
    mov     %rdi, %r10
    sub     %r8, %r10             # r10 = n - (n%4) = number of fully processed elements
    shl     $3, %r10              # multiply by 8 to get byte offset

    add     %r10, %rsi            # rsi now points to x + tail_offset
    add     %r10, %rdx            # rdx now points to y + tail_offset

.Ltail_loop:
    movsd   (%rsi), %xmm1         # load one double
    mulsd   %xmm0, %xmm1          # multiply by a (scalar)
    addsd   (%rdx), %xmm1         # add y
    movsd   %xmm1, (%rdx)         # store back

    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jne     .Ltail_loop

.Ldone:
    vzeroupper                    # clear upper half of ymm registers
    ret
    .size   axpy, .-axpy
