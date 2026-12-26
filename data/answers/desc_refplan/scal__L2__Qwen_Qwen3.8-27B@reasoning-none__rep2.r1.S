    .section .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a

    # Compute number of vector iterations: (n & -4) / 4
    mov rax, rdi            # rax = n
    and rax, rax, -4        # rax = n & -4
    shr rax, 2              # rax = number of 4-element groups

    # Broadcast a to ymm1
    vbroadcastsd ymm1, xmm0 # ymm1 = [a, a, a, a]

    # Vector loop: process 4 doubles at a time
    test rax, rax
    jz .scalar_part

.vec_loop:
    vmovupd ymm0, (rsi)     # load 4 doubles
    vmulpd  ymm0, ymm0, ymm1 # multiply by a
    vmovupd (rsi), ymm0     # store back
    add rsi, 32             # advance by 32 bytes (4 * 8)
    dec rax
    jnz .vec_loop

.scalar_part:
    # Now rsi points to x + 4 * ((n & -4) / 4)
    # Remaining elements: n - ((n & -4)) = n & 3
    # Reload n to compute remainder
    mov rcx, rdi            # rcx = n
    and rcx, rcx, 3         # rcx = n % 4 (remainder)

    test rcx, rcx
    jz .done

.scal_loop:
    vmulsd xmm0, (rsi), xmm1 # wait, xmm1 is ymm1, need to use xmm1 for scalar? 
    # Actually, we need to be careful. Let's use a different approach for scalar.
    # Let's reload a into xmm1 for scalar operations, or just use the low part of ymm1?
    # Actually, vmulsd works on 128-bit registers. Let's use xmm1 which holds a in the low 64 bits.
    # But wait, we used ymm1 for broadcast. The low 64 bits of ymm1 is a.
    # So we can use xmm1 for scalar multiply.
    
    vmulsd xmm2, (rsi), xmm1  # xmm2 = x[i] * a
    vmovsd (rsi), xmm2        # store back
    add rsi, 8
    dec rcx
    jnz .scal_loop

.done:
    vzeroupper
    ret
    .size scal, .-scal
