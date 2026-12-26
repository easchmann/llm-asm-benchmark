    .text
    .globl scal
    .type scal, @function

scal:
    # Inputs:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)

    # Broadcast a into all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Check if we have at least 4 elements
    movq %rdi, %rax         # rax = n
    shrq $2, %rax           # rax = n / 4 (number of vector iterations)
    jz .Ltail               # if n < 4, skip vector loop

    # Memory layout: process n/4 chunks of 4 doubles each
    andq $3, %rdi           # rdi = n % 4 (remainder for scalar tail)

.Lvector_loop:
    vmovupd (%rsi), %ymm0   # load 4 doubles
    vmulpd  %ymm1, %ymm0, %ymm0 # multiply by a
    vmovupd %ymm0, (%rsi)   # store back
    addq $32, %rsi          # advance pointer by 32 bytes
    decq %rax
    jnz .Lvector_loop

.Ltail:
    # rdi contains n % 4 (0 to 3)
    testq %rdi, %rdi
    jz .Ldone               # if remainder is 0, we're done

.Lscalar_loop:
    movsd (%rsi), %xmm0     # load 1 double
    mulsd %xmm1, %xmm0      # multiply by a
    movsd %xmm0, (%rsi)     # store back
    addq $8, %rsi           # advance pointer by 8 bytes
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
