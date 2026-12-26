    .section .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a

    # Compute number of vector iterations: (n & -4) / 4
    movq %rdi, %rax            # rax = n
    andq $-4, %rax             # rax = n & -4
    shrq $2, %rax              # rax = number of 4-element groups

    # Broadcast a to ymm1
    vbroadcastsd (%rsp), %ymm1  # This is wrong, we need to broadcast from xmm0
    
    # Actually, let's use a proper broadcast from xmm0
    # We can use vmovddup or just move xmm0 to ymm1 and shuffle
    
    # Let me redo this properly
    # Broadcast xmm0 to all 4 lanes of ymm1
    vmovsd %xmm0, %xmm1       # xmm1 = a (lower 64 bits)
    vmovddup %xmm1, %ymm1     # ymm1 = [a, a, a, a]

    # Vector loop: process 4 doubles at a time
    testq %rax, %rax
    jz .scalar_part

.vec_loop:
    vmovupd (%rsi), %ymm0      # load 4 doubles
    vmulpd  %ymm1, %ymm0, %ymm0 # multiply by a
    vmovupd %ymm0, (%rsi)      # store back
    addq $32, %rsi             # advance by 32 bytes (4 * 8)
    decq %rax
    jnz .vec_loop

.scalar_part:
    # Now rsi points to x + 4 * ((n & -4) / 4)
    # Remaining elements: n - ((n & -4)) = n & 3
    # Reload n to compute remainder
    movq %rdi, %rcx            # rcx = n
    andq $3, %rcx              # rcx = n % 4 (remainder)

    testq %rcx, %rcx
    jz .done

.scal_loop:
    vmulsd (%rsi), %xmm1, %xmm2 # xmm2 = x[i] * a (using low 64 bits of ymm1 which is a)
    vmovsd %xmm2, (%rsi)       # store back
    addq $8, %rsi
    decq %rcx
    jnz .scal_loop

.done:
    vzeroupper
    ret
    .size scal, .-scal
