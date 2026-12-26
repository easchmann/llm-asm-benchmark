    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # Check if n < 4 → jump to scalar tail
    cmp $4, %rdi
    jl  .Ltail

    # Broadcast a into all 4 lanes of ymm3
    vbroadcastsd %xmm0, %ymm3

    # Main vectorized loop: process 4 elements per iteration
    # Compute number of 4-element chunks: n / 4
    mov  %rdi, %rax
    shr  $2, %rax          # rax = n / 4 (floor)
    
.Lloop:
    # Load 4 doubles from x and y (unaligned)
    vmovupd (%rsi), %ymm1   # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2   # ymm2 = y[i..i+3]

    # Compute a * x[i..i+3] + y[i..i+3]
    vmulpd %ymm3, %ymm1, %ymm1   # ymm1 = a * x
    vaddpd %ymm2, %ymm1, %ymm1   # ymm1 = a*x + y

    # Store result back to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    add $32, %rsi
    add $32, %rdx

    # Decrement chunk counter and loop
    dec %rax
    jnz .Lloop

    # Compute remainder: n % 4
    mov  %rdi, %rax
    and  $3, %rax
    test %rax, %rax
    jz   .Ldone

    # Prepare for scalar tail: keep remainder count in rcx
    mov  %rax, %rcx

.Ltail:
    # Process one double at a time
    vmovsd (%rsi), %xmm1    # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1  # xmm1 = a * x[i]
    vmovsd (%rdx), %xmm2    # load y[i]
    vaddsd %xmm2, %xmm1, %xmm1  # xmm1 = a*x[i] + y[i]
    vmovsd %xmm1, (%rdx)    # store result

    # Advance pointers by 8 bytes
    add $8, %rsi
    add $8, %rdx

    # Loop until done
    dec %rcx
    jnz .Ltail

.Ldone:
    vzeroupper              # Clear upper bits of ymm registers (good practice)
    ret
    .size axpy, .-axpy
