.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = out (output array)

    # Zero vector and initialize global carry to 0
    vxorps  %ymm2, %ymm2, %ymm2       # ymm2 = 0
    vmovdqa %ymm2, %ymm3              # ymm3 (global carry) = 0

.Lvector_loop:
    cmp     $4, %rdi
    jl      .Lscalar_loop

    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Inclusive scan within 128-bit lanes (2 elements per lane)
    # ymm0 = [a0, a1, a2, a3]
    vpsrldq $8, %ymm0, %ymm1          # ymm1 = [0, a0, 0, a2]
    vpaddq  %ymm1, %ymm0, %ymm0       # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Propagate carry from low lane to high lane
    # Extract low 128 bits [a0, a0+a1]
    vextracti128 $0, %ymm0, %xmm1
    # Broadcast high qword (a0+a1) to both slots -> [a0+a1, a0+a1]
    vpermilpd $3, %xmm1, %xmm1
    # Insert into high 128 bits of ymm1, zero low 128 bits -> [0, 0, a0+a1, a0+a1]
    vinserti128 $1, %xmm1, %ymm2, %ymm1
    # Add cross-lane carry
    vpaddq  %ymm1, %ymm0, %ymm0       # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add global carry from previous iterations
    vpaddq  %ymm3, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Update global carry: broadcast last element (index 3) to all lanes
    vpermq  $0xFF, %ymm0, %ymm3

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lvector_loop

.Lscalar_loop:
    # Extract running sum (low 64 bits of global carry)
    vmovq   %xmm3, %rax

    test    %rdi, %rdi
    jz      .Lend

.Lscalar_iter:
    mov     (%rsi), %rcx
    add     %rcx, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Lscalar_iter

.Lend:
    ret

.size prefix_sum, .-prefix_sum
