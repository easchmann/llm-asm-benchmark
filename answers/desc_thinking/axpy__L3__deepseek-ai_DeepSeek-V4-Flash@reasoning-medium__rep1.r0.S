.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long), xmm0 = a (double), rsi = x (const double*), rdx = y (double*)
    testq %rdi, %rdi
    jle   .Lreturn           # if n <= 0, return

    # Broadcast a to both lanes of xmm1: xmm1 = [a, a]
    movapd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1

    # Process the vectorized part (2 doubles per iteration)
    movq   %rdi, %rcx        # rcx = n
    shrq   $1, %rcx          # rcx = n / 2  (number of 2-element blocks)
    jz     .Ltail            # if no full blocks, go to tail

.Lloop:
    movupd (%rsi), %xmm2     # load x[i], x[i+1]
    movupd (%rdx), %xmm3     # load y[i], y[i+1]
    mulpd  %xmm1, %xmm2      # xmm2 = a * [x[i], x[i+1]]
    addpd  %xmm2, %xmm3      # xmm3 = y[i] + a*x[i], y[i+1] + a*x[i+1]
    movupd %xmm3, (%rdx)     # store back to y
    addq   $16, %rsi         # advance x by 16 bytes (2 doubles)
    addq   $16, %rdx         # advance y by 16 bytes
    decq   %rcx
    jnz    .Lloop

.Ltail:
    # Handle the possible remaining scalar element (if n is odd)
    testb  $1, %dil          # check lowest bit of n
    jz     .Lreturn          # if even, done
    movsd  (%rsi), %xmm2
    mulsd  %xmm0, %xmm2      # a * x[last]
    addsd  (%rdx), %xmm2     # y[last] + a*x[last]
    movsd  %xmm2, (%rdx)

.Lreturn:
    ret

.section .note.GNU-stack,"",@progbits
