.text
.globl axpy
.type axpy, @function
axpy:
    # Arguments:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (const double*)
    #   %rdx = y (double*)

    cmp $4, %rdi
    jl  .Lscalar_only

    # Broadcast a into all 4 lanes of ymm3
    vbroadcastsd %xmm0, %ymm3

    # Main loop counter = n/4
    mov %rdi, %rax
    shr $2, %rax

.Lloop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    # ymm1 = a * x[i..i+3]
    vmulpd %ymm3, %ymm1, %ymm1
    # ymm1 = a*x + y
    vaddpd %ymm2, %ymm1, %ymm1
    # Store result back to y
    vmovupd %ymm1, (%rdx)

    # Advance pointers by 32 bytes (4 doubles)
    add $32, %rsi
    add $32, %rdx

    dec %rax
    jnz .Lloop

    # Compute remainder = n % 4
    mov %rdi, %rcx
    and $3, %rcx
    jz  .Ldone

    jmp .Ltail

.Lscalar_only:
    # n < 4, just process all elements one at a time
    mov %rdi, %rcx

.Ltail:
    # Process one element
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    add $8, %rsi
    add $8, %rdx

    dec %rcx
    jnz .Ltail

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
