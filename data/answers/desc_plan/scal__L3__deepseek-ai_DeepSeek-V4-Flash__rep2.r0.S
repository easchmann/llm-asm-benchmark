.globl scal
.type scal, @function
scal:
    # Args: rdi = n, rsi = a (double), rdx = x

    # Broadcast a into xmm1 for packed multiplication
    movddup %xmm0, %xmm1      # xmm1 = [a, a]

    # Compute loop counts
    movq %rdi, %rcx           # rcx = n
    shrq $1, %rcx             # rcx = n / 2 (number of full vectors)

    # Remainder count
    movq %rdi, %r8
    andq $1, %r8              # r8 = n & 1 (0 or 1)

    # Vector loop (process 2 doubles per iteration)
    testq %rcx, %rcx
    jz .Lscalar_loop          # skip if no full vectors

.Lvector_loop:
    movupd (%rdx), %xmm2       # load 2 doubles
    mulpd  %xmm1, %xmm2        # multiply by a (both lanes)
    movupd %xmm2, (%rdx)       # store back
    addq   $16, %rdx           # advance pointer by 16 bytes
    decq   %rcx
    jnz    .Lvector_loop

.Lscalar_loop:
    testq  %r8, %r8
    jz     .Ldone
    movsd  (%rdx), %xmm2       # load 1 double
    mulsd  %xmm0, %xmm2        # multiply by a (scalar)
    movsd  %xmm2, (%rdx)       # store back
    # No need to advance pointer further, done

.Ldone:
    ret
.size scal, .-scal
