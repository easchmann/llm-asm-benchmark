.section .text
.global dot
.type dot, @function
dot:
    # RDI = n (long), RSI = x (const double*), RDX = y (const double*)
    # Return dot product in XMM0

    mov     rax, rdi            # rax = n
    shr     rax, 2              # rax = n / 4 (number of vector iterations)
    mov     rcx, rdi
    and     rcx, 3              # rcx = n % 4 (remainder)

    vxorpd  ymm0, ymm0, ymm0    # zero accumulator (YMM0)

    test    rax, rax
    jz      .Lremainder

.Lvector_loop:
    vmovupd ymm1, [rsi]         # load 4 doubles from x
    vmovupd ymm2, [rdx]         # load 4 doubles from y
    vmulpd  ymm1, ymm1, ymm2    # multiply pairs
    vaddpd  ymm0, ymm0, ymm1    # accumulate
    add     rsi, 32             # advance pointers by 4*8 bytes
    add     rdx, 32
    dec     rax
    jnz     .Lvector_loop

.Lremainder:
    # Horizontal sum of YMM0 into XMM0
    vextractf128 xmm1, ymm0, 1  # high 128 bits (doubles 2,3)
    vaddpd  xmm0, xmm0, xmm1    # xmm0 = [d0+d2, d1+d3]
    vhaddpd xmm0, xmm0, xmm0    # xmm0[0] = (d0+d2)+(d1+d3) = total sum

    test    rcx, rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  xmm1, [rsi]         # load x[i]
    vmulsd  xmm1, xmm1, [rdx]   # multiply by y[i]
    vaddsd  xmm0, xmm0, xmm1    # accumulate
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                  # clean upper YMM state for SSE callers
    ret

.size dot, .-dot
