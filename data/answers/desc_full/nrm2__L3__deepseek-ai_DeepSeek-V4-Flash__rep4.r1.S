    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # System V: n -> %rdi, x -> %rsi
    # Returns in %xmm0

    # n is at least 1, but handle n=0 just in case
    testq %rdi, %rdi
    jle .Lzero

    # First pass: find max absolute value
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %rax
    movq %rsi, %rdx
    
    # Load first vector and compute abs values
    vmovupd (%rdx), %ymm1
    vandpd .Labsmask(%rip), %ymm1, %ymm1
    vmovapd %ymm1, %ymm2          # max so far = first abs values
    
    # Process remaining 4-element blocks
    decq %rax
    jz .Lmax_done
    xorl %r8d, %r8d
.Lmax_loop:
    vmovupd 32(%rdx,%r8,8), %ymm3
    vandpd .Labsmask(%rip), %ymm3, %ymm3
    vmaxpd %ymm2, %ymm3, %ymm2
    addq $4, %r8
    decq %rax
    jnz .Lmax_loop

.Lmax_done:
    # Horizontal max of ymm2 -> xmm0
    vperm2f128 $0x88, %ymm2, %ymm2, %ymm3
    vmaxpd %xmm2, %xmm3, %xmm4
    vpermilpd $0x01, %xmm4, %xmm5
    vmaxsd %xmm4, %xmm5, %xmm0

    # Check if max is zero
    vxorpd %xmm6, %xmm6, %xmm6
    vucomisd %xmm0, %xmm6
    je .Lzero

    # Store max in xmm7 and compute scale = 1/max
    movsd %xmm0, %xmm7
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm6    # scale vector

    # Second pass: accumulate scaled squares
    vxorpd %ymm4, %ymm4, %ymm4
    movq %rdi, %rax
    movq %rsi, %rdx
    
    # First vector
    vmovupd (%rdx), %ymm2
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    
    # Remaining blocks
    decq %rax
    jz .Lsum_done
    xorl %r8d, %r8d
.Lsum_loop:
    vmovupd 32(%rdx,%r8,8), %ymm2
    vmulpd %ymm6, %ymm2, %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm4, %ymm4
    addq $4, %r8
    decq %rax
    jnz .Lsum_loop

.Lsum_done:
    # Horizontal sum of ymm4 -> xmm0
    vperm2f128 $0x88, %ymm4, %ymm4, %ymm2
    vaddpd %xmm4, %xmm2, %xmm3
    vpermilpd $0x01, %xmm3, %xmm2
    vaddsd %xmm3, %xmm2, %xmm0

    # result = max * sqrt(sum)
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    ret

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

    .section .rodata
    .align 32
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

    .size nrm2, .-nrm2
