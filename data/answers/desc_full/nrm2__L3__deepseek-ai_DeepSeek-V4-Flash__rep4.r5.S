    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in %rdi, x in %rsi
    # returns in %xmm0

    # Copy arguments
    movq %rdi, %r10              # save n
    movq %rsi, %r11              # save x

    # First pass: find max absolute value using scalar loop for simplicity
    vxorpd %xmm7, %xmm7, %xmm7   # max = 0.0
    xorl %r8d, %r8d              # index = 0

.Lmax_loop:
    # Load absolute value
    vmovsd (%r11,%r8,8), %xmm0
    vandpd .Labsmask(%rip), %xmm0, %xmm0
    vmaxsd %xmm0, %xmm7, %xmm7   # max = max(max, |x[i]|)
    incq %r8
    cmpq %r10, %r8
    jb .Lmax_loop

    # Check if max is zero
    vxorpd %xmm6, %xmm6, %xmm6
    vucomisd %xmm6, %xmm7
    je .Lzero

    # scale = 1/max
    movsd .Lone(%rip), %xmm0
    divsd %xmm7, %xmm0           # xmm0 = scale
    vbroadcastsd %xmm0, %ymm6    # ymm6 = scale packed

    # Second pass: accumulate scaled squares
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0

    # Process full groups of 4
    movq %r10, %rax
    movq %r10, %rcx              # save n
    shrq $2, %rax               # rax = n/4
    testq %rax, %rax
    jz .Lsum_remainder_start

    # Vector loop
    movq $0, %r8                 # offset = 0
    movq %rax, %r9               # count of groups

.Lsum_loop:
    vmovupd (%r11,%r8,8), %ymm1
    vmulpd %ymm6, %ymm1, %ymm1   # x*scale
    vmulpd %ymm1, %ymm1, %ymm1   # (x*scale)^2
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r8
    decq %r9
    jnz .Lsum_loop

    # Horizontal sum of ymm0 -> xmm5
    vperm2f128 $0x88, %ymm0, %ymm0, %ymm2   # high 128 bits -> low
    vaddpd %xmm0, %xmm2, %xmm5              # add low and high 128
    vpermilpd $0x01, %xmm5, %xmm2           # swap doubles in xmm5
    vaddsd %xmm5, %xmm2, %xmm5              # add the two doubles

    # Process remainder (0 to 3 elements)
    movq %rcx, %rax
    andq $3, %rax               # remainder = n % 4
    testq %rax, %rax
    jz .Lsum_done

    # Process remainder elements starting at index r8 (already at multiple of 4)
    vxorpd %xmm2, %xmm2, %xmm2  # scalar sum for remainder
    xorl %r9d, %r9d             # counter
.Lrem_loop:
    vmovsd (%r11,%r8,8), %xmm1
    vmulsd %xmm6, %xmm1, %xmm3   # x*scale (xmm6 low has scale)
    vmulsd %xmm3, %xmm3, %xmm3   # (x*scale)^2
    vaddsd %xmm3, %xmm2, %xmm2
    incq %r8
    incq %r9
    cmpq %rax, %r9
    jb .Lrem_loop

    # Add remainder sum to full sum
    vaddsd %xmm2, %xmm5, %xmm5
    jmp .Lsum_done

.Lsum_remainder_start:
    # No full groups, process all elements as remainder
    movq %r10, %rax
    vxorpd %xmm2, %xmm2, %xmm2  # scalar sum
    xorl %r8d, %r8d             # counter
.Lrem_loop2:
    vmovsd (%r11,%r8,8), %xmm1
    vmulsd %xmm6, %xmm1, %xmm3   # x*scale
    vmulsd %xmm3, %xmm3, %xmm3   # (x*scale)^2
    vaddsd %xmm3, %xmm2, %xmm2
    incq %r8
    cmpq %rax, %r8
    jb .Lrem_loop2
    vmovapd %xmm2, %xmm5

.Lsum_done:
    # result = max * sqrt(sum)
    vsqrtsd %xmm5, %xmm5, %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    ret

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2

    .section .rodata
    .align 32
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
