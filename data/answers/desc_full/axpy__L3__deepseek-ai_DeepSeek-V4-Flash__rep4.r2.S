.globl axpy
.text

axpy:
    # System V calling convention:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a into all elements of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Check if n is large enough for vectorization (at least 8 elements)
    cmp $8, %rdi
    jl .Lscalar_only

    # Vectorized loop processing 8 doubles at a time
    xor %rax, %rax          # i = 0
    mov %rdi, %r8           # remaining = n
    
.Lvector_loop:
    # Check if we have at least 8 elements remaining
    cmp $8, %r8
    jl .Lscalar_loop        # If less than 8, go to scalar loop
    
    # Load 8 doubles from x and y
    vmovupd (%rsi, %rax, 8), %ymm2
    vmovupd (%rdx, %rax, 8), %ymm3

    # y[i..i+7] += a * x[i..i+7]
    vfmadd231pd %ymm1, %ymm2, %ymm3

    # Store back
    vmovupd %ymm3, (%rdx, %rax, 8)

    add $8, %rax
    sub $8, %r8
    jmp .Lvector_loop

.Lscalar_only:
    # n < 8, process all with scalar loop
    xor %rax, %rax          # i = 0
    mov %rdi, %r8           # remaining = n

.Lscalar_loop:
    # Check if we have any elements remaining
    test %r8, %r8
    jz .Ldone
    
    # Load one element
    movsd (%rsi, %rax, 8), %xmm2   # load x[i]
    movsd (%rdx, %rax, 8), %xmm3   # load y[i]

    # y[i] += a * x[i]
    vfmadd231sd %xmm0, %xmm2, %xmm3

    movsd %xmm3, (%rdx, %rax, 8)   # store y[i]

    inc %rax
    dec %r8
    jmp .Lscalar_loop

.Ldone:
    vzeroupper  # Clear upper bits of YMM registers before returning
    ret
