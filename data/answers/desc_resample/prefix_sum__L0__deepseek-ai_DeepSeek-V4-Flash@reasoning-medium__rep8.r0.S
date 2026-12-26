    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor r9d, r9d              # s = 0
    xor r10d, r10d            # i = 0
    cmp rdi, 4
    jl  .Lscalar_loop

.Lvector_loop:
    lea r11, [r10+4]
    cmp r11, rdi
    jg  .Lscalar_loop         # if i+4 > n, fall back to scalar

    # Load 4 elements: a[i], a[i+1], a[i+2], a[i+3]
    vmovdqu ymm0, [rsi + r10*8]

    # Extract low/high 128-bit halves
    vextractf128 xmm1, ymm0, 0   # low half
    vextractf128 xmm2, ymm0, 1   # high half

    # Low prefix: [a0, a0+a1]
    vmovdqa xmm3, xmm1
    pslldq $8, xmm3, xmm3       # shift left by 8 bytes -> [0, a0]
    paddq   xmm1, xmm3          # [a0, a0+a1]

    # High prefix (local): [a2, a2+a3]
    vmovdqa xmm4, xmm2
    pslldq $8, xmm4, xmm4       # [0, a2]
    paddq   xmm2, xmm4          # [a2, a2+a3]

    # Adjust high prefix by adding a0+a1 (low prefix sum)
    vpermilpd $0b11, %xmm1, %xmm5  # broadcast high element of xmm1
    paddq   xmm2, xmm5             # [a2+low_sum, a2+a3+low_sum]

    # Recombine into ymm0
    vinserti128 $0, %xmm1, %ymm0, %ymm0
    vinserti128 $1, %xmm2, %ymm0, %ymm0

    # Add current total `s` (broadcast) to all elements
    vmovq   %r9, %xmm6
    vpbroadcastq %xmm6, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, [rdx + r10*8]

    # Update s = out[i+3] (last element of stored vector)
    vextracti128 $1, %ymm0, %xmm7
    vpextrq $1, %xmm7, %r9

    add r10, 4
    jmp .Lvector_loop

.Lscalar_loop:
    cmp r10, rdi
    jge .Lend
    mov rax, [rsi + r10*8]
    add r9, rax
    mov [rdx + r10*8], r9
    inc r10
    jmp .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
