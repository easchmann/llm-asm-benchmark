	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
    # rdi = n
    # rsi = x

    # Save n in rax for tail loop limit
    mov    %rdi, %rax       # rax = n

    # Compute vector loop limit: rcx = (n / 4) * 4
    mov    %rdi, %rcx
    and    $-4, %rcx        # rcx = (n/4)*4

    # Initialize vector accumulator to zero
    vpxor  %ymm0, %ymm0, %ymm0

    # i = 0
    xor    %rdi, %rdi       # rdi is the loop counter i

    # Vector loop: process 4 doubles at a time
.Lvector_loop:
    cmp    %rcx, %rdi
    jge    .Lvector_done

    # Load 4 doubles from x[i..i+3]
    vmovupd (%rsi), %ymm1
    
    # Square each element
    vmulpd  %ymm1, %ymm1, %ymm1
    
    # Accumulate
    vaddpd  %ymm0, %ymm0, %ymm1
    
    # Update pointers
    add    $32, %rsi        # advance pointer by 4 * 8 bytes
    add    $4, %rdi         # advance index by 4

    jmp    .Lvector_loop

.Lvector_done:

    # Tail loop: process remaining elements (1 to 3 elements)
    # Use AVX instructions to avoid partial register penalty on ymm0/ymm1
.Ltail_loop:
    cmp    %rax, %rdi
    jge    .Ltail_done

    # Load single double. 
    # Note: vmovsd with YMM destination zeroes the upper 128 bits.
    vmovsd  (%rsi), %ymm1
    
    # Square the element (only low 64 bits non-zero, so rest remain 0)
    vmulpd  %ymm1, %ymm1, %ymm1
    
    # Accumulate into ymm0
    vaddpd  %ymm0, %ymm0, %ymm1
    
    add    $8, %rsi         # advance pointer by 1 * 8 bytes
    inc    %rdi             # advance index by 1

    jmp    .Ltail_loop

.Ltail_done:

    # Now ymm0 contains [S0, S1, S2, S3]
    # Reduce to scalar sum

    # Extract high 128 bits [S2, S3] into xmm1
    vextractf128 $1, %ymm0, %xmm1
    
    # Extract low 128 bits [S0, S1] into xmm2
    vextractf128 $0, %ymm0, %xmm2
    
    # Add them element-wise: xmm1 = [S2+S0, S3+S1]
    vaddpd %xmm1, %xmm2, %xmm1
    
    # Move high 64 bits (S3+S1) to low 64 bits of xmm2
    # movhlps xmm2, xmm1 -> xmm2[0] = xmm1[1] = S3+S1
    movhlps %xmm1, %xmm2
    
    # Add the two partial sums: xmm1[0] = (S2+S0) + (S3+S1)
    addsd %xmm1, %xmm2, %xmm1

    # Move result to xmm0 for return
    movapd %xmm1, %xmm0

    # Compute square root
    sqrtsd %xmm0, %xmm0

    # Clear upper 128 bits of YMM registers to comply with AVX state expectations
    vzeroupper

    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
