# check-popcount-2-popcount.S

.intel_syntax noprefix
.text
.globl popcount

popcount:
    # System V Register Args: rdi = n, rsi = a, rdx = counts
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    
    mov rcx, rdi        # rcx = n (Main loop counter)
    test rcx, rcx
    jle done            # Should not happen (n>=1) but robust
    
    # Determine number of 32-byte (4x 64-bit) chunks
    mov r9, rcx
    shr r9, 2           # r9 = n / 4
    and rcx, 3          # rcx = n % 4 (Remainder for scalar)

    test r9, r9
    jz scalar_setup     # Skip vector loop if n < 4

    # --- SSE2/AVX2 Constants ---
    # ymm4 = 0x5555...
    movabs rax, 0x5555555555555555
    movq xmm4, rax
    vpbroadcastq ymm4, xmm4

    # ymm5 = 0x3333...
    movabs rax, 0x3333333333333333
    movq xmm5, rax
    vpbroadcastq ymm5, xmm5

    # ymm6 = 0x0F0F...
    movabs rax, 0x0F0F0F0F0F0F0F0F
    movq xmm6, rax
    vpbroadcastq ymm6, xmm6
    
    vpxor ymm7, ymm7, ymm7  # Zero

vector_loop:
    vmovdqu ymm0, [rsi]
    vmovdqu ymm1, [rsi+32]

    # 1. y = (x & 55) - ((x >> 1) & 55)
    vpsrlq  ymm2, ymm0, 1
    vpsrlq  ymm3, ymm1, 1
    
    vpand   ymm2, ymm2, ymm4
    vpand   ymm3, ymm3, ymm4
    vpand   ymm0, ymm0, ymm4
    vpand   ymm1, ymm1, ymm4
    
    vpsubb  ymm0, ymm0, ymm2
    vpsubb  ymm1, ymm1, ymm3

    # 2. z = (y & 33) + ((y >> 2) & 33)
    vpsrlq  ymm2, ymm0, 2
    vpsrlq  ymm3, ymm1, 2
    
    vpand   ymm2, ymm2, ymm5
    vpand   ymm3, ymm3, ymm5
    vpand   ymm0, ymm0, ymm5
    vpand   ymm1, ymm1, ymm5
    
    vpaddb  ymm0, ymm0, ymm2
    vpaddb  ymm1, ymm1, ymm3

    # 3. Compress nibbles to bytes: (z + (z >> 4)) & 0x0F
    vpsrlq  ymm2, ymm0, 4
    vpsrlq  ymm3, ymm1, 4
    
    vpaddb  ymm0, ymm0, ymm2
    vpaddb  ymm1, ymm1, ymm3
    
    vpand   ymm0, ymm0, ymm6
    vpand   ymm1, ymm1, ymm6

    # 4. Sum bytes in 64-bit lanes
    # Using vpsadbw with a zero vector sums all 8 bytes in each 64-bit block
    # and writes the result to that block. Result is UINT64.
    vpsadbw ymm0, ymm0, ymm7
    vpsadbw ymm1, ymm1, ymm7

    vmovdqu [rdx],      ymm0
    vmovdqu [rdx + 32], ymm1

    add rsi, 64
    add rdx, 64
    dec r9
    jnz vector_loop

scalar_setup:
    test rcx, rcx
    jz done

    # --- Scalar Loop for Remainder ---
    # rcx = remaining count (1 to 3)

scalar_loop:
    mov rax, [rsi]
    
    # Word Popcount algorithm:
    # x = x - ((x >> 1) & 0x55..)
    mov r12, rax
    shr r12, 1
    movabs r10, 0x5555555555555555
    and r12, r10
    sub rax, r12

    # x = (x & 0x33..) + ((x >> 2) & 0x33..)
    mov r12, rax
    shr r12, 2
    movabs r10, 0x3333333333333333
    and r12, r10
    and rax, r10
    add rax, r12
    
    # x = (x + (x >> 4)) & 0x0F..
    mov r12, rax
    shr r12, 4
    add rax, r12
    movabs r10, 0x0F0F0F0F0F0F0F0F
    and rax, r10
    
    # x = x * 0x01..01 >> 56
    mov r12, 0x0101010101010101
    mul r12
    shr rax, 56
    
    mov [rdx], rax
    add rsi, 8
    add rdx, 8
    dec rcx
    jnz scalar_loop

done:
    pop r12
    pop rbx
    pop rbp
    ret
