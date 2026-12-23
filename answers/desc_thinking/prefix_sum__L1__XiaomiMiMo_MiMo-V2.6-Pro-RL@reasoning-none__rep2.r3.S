    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    mov %rdi, %rcx
    and $3, %rcx          # rcx = n % 4  (tail count)
    shr $2, %rdi          # rdi = n / 4  (number of 4-element chunks)

    vpxor %ymm3, %ymm3, %ymm3     # zero register used by vpblendd
    vpxor %ymm9, %ymm9, %ymm9     # running sum in broadcast form (0)

    test %rdi, %rdi
    jz .Ltail_prep

.Lvloop:
    vmovdqu (%rsi), %ymm4         # ymm4 = [x0, x1, x2, x3]

    # Swap each pair of 64-bit lanes -> [x1, x0, x3, x2]
    vpermq $0xB1, %ymm4, %ymm5

    # Keep only positions 1 and 3 -> [0, x0, 0, x2]
    # vpblendd $imm: dst[i] = imm[i] ? src2[i] : src1[i]
    # imm = 0x33 = 0b00110011 -> dwords 0,1,4,5 take from zero register
    vpblendd $0x33, %ymm5, %ymm3, %ymm6

    # lane-wise horizontal step: [x0, x0+x1, x2, x2+x3]
    vpaddq %ymm4, %ymm6, %ymm7

    # Broadcast lane 1 (= x0+x1) across all 4 lanes
    vpermq $0x55, %ymm7, %ymm8    # imm 0x55 -> every output selects source[1]

    # Keep only positions 2 and 3 -> [0, 0, s1, s1]
    # imm = 0x0F = 0b00001111 -> dwords 0..3 take from zero register
    vpblendd $0x0F, %ymm8, %ymm3, %ymm8

    # ymm7 now = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]  (prefix within this chunk)
    vpaddq %ymm7, %ymm8, %ymm7

    # Add the accumulated running sum (broadcast).
    vpaddq %ymm9, %ymm7, %ymm7

    vmovdqu %ymm7, (%rdx)

    # Update running sum to the last lane (= running total after this chunk).
    vpermq $0xFF, %ymm7, %ymm9    # imm 0xFF -> every output selects source[3]

    add $32, %rsi
    add $32, %rdx
    dec %rdi
    jnz .Lvloop

.Ltail_prep:
    # Move the broadcast running sum into a GP register for the scalar tail.
    vmovq %xmm9, %r10

    test %rcx, %rcx
    jz .Ldone

.Lsloop:
    mov (%rsi), %r11
    add %r11, %r10
    mov %r10, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Lsloop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
