    .text
    .globl axpy
axpy:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)
    # Compute y[i] += a * x[i] for i = 0 .. n-1

    # Preserve n to compute remainder later
    mov %rdi, %r8
    and $3, %r8d            # r8 = n % 4 (remainder)

    # If n < 4, handle everything scalar
    cmp $4, %rdi
    jl  .Lscalar

    # ----- Vector loop (4 doubles per iteration) -----
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4 (number of vector iterations)

    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.Lloop:
    vmovupd (%rsi), %ymm1   # load 4 x values
    vmovupd (%rdx), %ymm2   # load 4 y values
    vmulpd %ymm0, %ymm1, %ymm1   # ymm1 = a * x
    vaddpd %ymm1, %ymm2, %ymm2   # ymm2 = y + a*x
    vmovupd %ymm2, (%rdx)   # store result back to y

    add $32, %rsi           # advance x pointer (4 doubles * 8 bytes)
    add $32, %rdx           # advance y pointer
    dec %rcx
    jnz .Lloop

    # ----- Handle remainder (n % 4) scalar -----
    mov %r8, %rax           # rax = remainder
    test %rax, %rax
    jz  .Ldone              # no remainder, done
    jmp .Lscalar_loop       # otherwise process remaining elements

.Lscalar:
    # n < 4: process all n elements scalar
    mov %rdi, %rax          # rax = n

.Lscalar_loop:
    # *y += a * *x
    movsd (%rsi), %xmm1     # load x[i]
    mulsd %xmm0, %xmm1      # xmm1 = a * x[i]
    movsd (%rdx), %xmm2     # load y[i]
    addsd %xmm1, %xmm2      # xmm2 = y[i] + a*x[i]
    movsd %xmm2, (%rdx)     # store back to y[i]

    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    vzeroupper              # clear upper parts of YMM registers before returning
    ret
