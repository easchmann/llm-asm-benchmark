    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Returns sqrt(sum(x[i]^2)) in xmm0

    # rax = n
    mov    rax, rdi
    
    # rdx = n & ~3 (largest multiple of 4 <= n)
    mov    rdx, rdi
    and    rdx, -4

    # r8 = pointer for vector loop (starts at x)
    mov    r8, rsi
    # r9 = end of vector loop = rsi + rdx*8
    lea    r9, [rsi + rdx*8]

    # Clear ymm0 accumulator
    vxorps ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    .Lvec_loop:
    cmp    r8, r9
    jge    .Lvec_done
    vmovupd ymm1, (r8)
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    add    r8, 32
    jmp    .Lvec_loop

    .Lvec_done:
    # Reduce ymm0 to xmm0
    # ymm0 has 4 doubles: [d3, d2, d1, d0] where d0 is in low 64 bits
    # Step 1: Get low 128 bits into xmm0
    vextractf128 xmm0, ymm0, 0    # xmm0 = low 128 bits (d0, d1)
    # Step 2: Get high 128 bits into xmm1
    vextractf128 xmm1, ymm0, 1    # xmm1 = high 128 bits (d2, d3)
    # Step 3: Add them
    vaddpd xmm0, xmm0, xmm1       # xmm0 = (d0+d2, d1+d3)
    
    # Now add the two doubles in xmm0
    # xmm0 = [a, b] where a = d0+d2 (low 64 bits), b = d1+d3 (high 64 bits)
    # We want a + b
    # Use vpermilps to get b into low 64 bits of a temp
    # vpermilps xmm1, xmm0, 0x54 (01010100b):
    #   New el0 = old el2, New el1 = old el3, New el2 = old el0, New el3 = old el1
    #   So xmm1 = [el2, el3, el0, el1]
    #   Low 64 bits of xmm1 = el2 and el3 = the high 64 bits of original xmm0 = b
    vpermilps xmm1, xmm0, 0x54    # xmm1 low 64 = high 64 of xmm0
    vaddsd xmm0, xmm0, xmm1       # xmm0 = a + b

    # Set up scalar loop for remaining elements
    # r8 = r9 = start of scalar part = x + (n & ~3) * 8
    # End = x + n * 8
    lea    r9, [rsi + rax*8]      # r9 = end of scalar loop = x + n*8

    .Lscalar_loop:
    cmp    r8, r9
    jge    .Lscalar_done
    vmovsd xmm1, (r8)
    vmulsd xmm1, xmm1, xmm1
    vaddsd xmm0, xmm0, xmm1
    add    r8, 8
    jmp    .Lscalar_loop

    .Lscalar_done:
    # Take square root
    vsqrtsd xmm0, xmm0, xmm0

    # Clean up ymm registers
    vzeroupper

    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
