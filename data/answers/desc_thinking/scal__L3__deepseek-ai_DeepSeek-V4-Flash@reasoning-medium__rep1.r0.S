    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq %rdi, %rdi
    jle .Lret_zero          # if n <= 0, return

    # Broadcast a to all four double lanes in ymm1
    vbroadcastsd %xmm0, %ymm1

    # Compute number of elements to process in vector: n & ~3
    movq %rdi, %rax
    andq $-4, %rax          # rax = (n / 4) * 4
    xorl %edx, %edx         # index i = 0

    # If vector count is zero, skip vector loop
    testq %rax, %rax
    jz .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles from x[i:i+3]
    vmovupd (%rsi, %rdx, 8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %rdx, 8)
    addq $4, %rdx           # i += 4
    cmpq %rax, %rdx
    jl .Lvector_loop

.Lscalar_loop:
    # Process remaining elements from i to n-1
    movq %rdi, %rcx
    subq %rdx, %rcx         # remaining = n - i
    jle .Ldone

.Lscalar_loop_inner:
    movsd (%rsi, %rdx, 8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rdx, 8)
    incq %rdx
    decq %rcx
    jnz .Lscalar_loop_inner

.Ldone:
    vzeroupper
.Lret_zero:
    ret
.size scal, .-scal
