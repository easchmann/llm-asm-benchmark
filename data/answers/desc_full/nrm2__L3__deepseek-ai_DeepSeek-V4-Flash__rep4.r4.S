    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # n in %rdi, x in %rsi
    # returns in %xmm0

    # First pass: find max absolute value
    movq %rdi, %rax
    movq %rsi, %rdx
    
    # Load first element as initial max
    vmovsd (%rdx), %xmm0
    vandpd .Labsmask(%rip), %xmm0, %xmm0
    movq $1, %r8
    cmpq %rax, %r8
    jae .Lmax_done

.Lmax_loop:
    vmovsd (%rdx,%r8,8), %xmm1
    vandpd .Labsmask(%rip), %xmm1, %xmm1
    vmaxsd %xmm0, %xmm1, %xmm0
    incq %r8
    cmpq %rax, %r8
    jb .Lmax_loop

.Lmax_done:
    vmovapd %xmm0, %xmm7   # save max in xmm7

    # Check if max is zero
    vxorpd %xmm6, %xmm6, %xmm6
    vucomisd %xmm6, %xmm0
    je .Lzero

    # scale = 1/max
    movsd .Lone(%rip), %xmm1
    divsd %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm6   # scale vector

    # Second pass: accumulate scaled squares
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0

    # Process full groups of 4
    movq %rdi, %rax
    movq %rdi, %rcx              # save n for later
    shrq $2, %rax               # rax = n/4
    testq %rax, %rax
    jz .Lsum_remainder_start

    # First group
    vmovupd (%rsi), %ymm1
    vmulpd %ymm6, %ymm1, %ymm1   # x*scale
    vmulpd %ymm1, %ymm1, %ymm1   # (x*scale)^2
    vaddpd %ymm1, %ymm0, %ymm0
    
    decq %rax
    jz .Lsum_full_done
    movq $1, %r8
.Lsum_loop:
    vmovupd (%rsi,%r8,8), %ymm1
    vmulpd %ymm6, %ymm1, %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    incq %r8
    decq %rax
    jnz .Lsum_loop

.Lsum_full_done:
    # Horizontal sum of ymm0 -> xmm5
    vperm2f128 $0x88, %ymm0, %ymm0, %ymm2
    vaddpd %xmm0, %xmm2, %xmm5
    vpermilpd $0x01, %xmm5, %xmm2
    vaddsd %xmm5, %xmm2, %xmm5

    # Process remainder (0 to 3 elements)
    movq %rcx, %rax
    andq $3, %rax               # remainder = n % 4
    testq %rax, %rax
    jz .Lsum_done

    # Calculate how many elements processed in full groups
    movq %rcx, %r8
    andq $-4, %r8               # r8 = n - remainder (number of full elements)
    
    # Process remainder elements starting at index r8
    vxorpd %xmm2, %xmm2, %xmm2  # scalar sum for remainder
    xorl %r9d, %r9d             # counter
.Lrem_loop:
    vmovsd (%rsi,%r8,8), %xmm1
    vmulsd %xmm6, %xmm1, %xmm3   # x*scale (xmm6 has scale in low element)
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
    movq %rcx, %rax
    vxorpd %xmm2, %xmm2, %xmm2  # scalar sum
    xorl %r8d, %r8d             # counter
.Lrem_loop2:
    vmovsd (%rsi,%r8,8), %xmm1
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
