    .text
    .globl  axpy
    .type   axpy, @function

axpy:
    # Register usage:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y
    #   rcx = loop counter (i)
    #   ymm1 = loaded vector from x
    #   ymm2 = loaded vector from y
    #   ymm3 = result vector

    test    %rdi, %rdi
    jle     .Ldone              # if n <= 0, return

    # Check if we can use 256-bit (AVX2) for the main loop
    # We'll use 4 doubles per iteration (32 bytes)
    mov     %rdi, %rcx
    shr     $2, %rcx            # rcx = n / 4 (number of vector iterations)
    jz      .Lscalar            # if fewer than 4 elements, go scalar

    # Alignment checks: not strictly required, but we'll do unaligned loads/stores
    # to keep it simple and correct for any alignment.

1:  # Vector loop: process 4 doubles at a time
    vmovupd (%rsi), %ymm1       # load 4 x[i]
    vmovupd (%rdx), %ymm2       # load 4 y[i]
    vfmadd231pd %ymm1, %ymm0, %ymm2  # ymm2 = a * x + y (using FMA)
    vmovupd %ymm2, (%rdx)       # store back to y

    add     $32, %rsi           # advance x by 4 doubles
    add     $32, %rdx           # advance y by 4 doubles
    dec     %rcx
    jnz     1b

    # Handle remainder (n % 4)
    mov     %rdi, %rcx
    and     $3, %rcx            # rcx = n mod 4
    jz      .Ldone

.Lscalar:
    # Scalar loop for the last 1-3 elements
    xor     %eax, %eax          # i = 0
2:
    movsd   (%rsi,%rax,8), %xmm1  # load x[i]
    movsd   (%rdx,%rax,8), %xmm2  # load y[i]
    vfmadd231sd %xmm1, %xmm0, %xmm2 # xmm2 = a * x + y
    movsd   %xmm2, (%rdx,%rax,8)   # store y[i]
    inc     %rax
    cmp     %rcx, %rax
    jl      2b

.Ldone:
    ret
    .size   axpy, .-axpy
