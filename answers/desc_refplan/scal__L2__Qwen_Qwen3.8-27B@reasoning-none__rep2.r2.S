    .section .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a

    # Compute number of vector iterations: (n & -4) / 4
    movq rax, rdi            # rax = n
    andq rax, rax, -4        # rax = n & -4
    shrq rax, 2              # rax = number of 4-element groups

    # Broadcast a to ymm1
    vbroadcastsd ymm1, xmm0  # ymm1 = [a, a, a, a]

    # Vector loop: process 4 doubles at a time
    testq rax, rax
    jz .scalar_part

.vec_loop:
    vmovupd ymm0, (rsi)      # load 4 doubles
    vmulpd  ymm0, ymm0, ymm1 # multiply by a
    vmovupd (rsi), ymm0      # store back
    addq rsi, 32             # advance by 32 bytes (4 * 8)
    decq rax
    jnz .vec_loop

.scalar_part:
    # Now rsi points to x + 4 * ((n & -4) / 4)
    # Remaining elements: n - ((n & -4)) = n & 3
    # Reload n to compute remainder
    movq rcx, rdi            # rcx = n
    andq rcx, rcx, 3         # rcx = n % 4 (remainder)

    testq rcx, rcx
    jz .done

.scal_loop:
    vmulsd xmm2, (rsi), xmm1 # xmm2 = x[i] * a (using low 64 bits of ymm1 which is a)
    vmovsd (rsi), xmm2       # store back
    addq rsi, 8
    decq rcx
    jnz .scal_loop

.done:
    vzeroupper
    ret
    .size scal, .-scal
