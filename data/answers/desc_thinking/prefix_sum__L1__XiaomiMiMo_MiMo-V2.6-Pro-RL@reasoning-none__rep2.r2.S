    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    push %rbx

    mov %rdi, %rcx
    and $3, %rcx        # rcx = n % 4
    shr $2, %rdi        # rdi = n / 4

    xor %r10d, %r10d    # r10 = scalar running sum (for tail)
    vpxor %ymm1, %ymm1, %ymm1   # ymm1 = 0  (vector running sum broadcast)

    test %rdi, %rdi
    jz .Ltail

    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = 0 (zero vector for blending)

.Lvloop:
    vmovdqu (%rsi), %ymm3       # ymm3 = [x0, x1, x2, x3]

    # 1. Shift left 64 within each 128-bit lane
    vpsllq $64, %ymm3, %ymm4    # ymm4 = [0, x0, 0, x2]
    vpaddq %ymm4, %ymm3, %ymm5  # ymm5 = [x0, x0+x1, x2, x2+x3]

    # 2. Get s1 = x0+x1 (lane 1 of ymm5) and add it to lane upper elements
    vpermq $0x55, %ymm5, %ymm6  # ymm6 = [s1, s1, s1, s1] where s1 = x0+x1
    vpblendd $0xF0, %ymm6, %ymm0, %ymm6  # ymm6 = [0, 0, s1, s1]
    vpaddq %ymm6, %ymm5, %ymm5  # ymm5 = [x0, x0+x1, x2+s1, x2+x3+s1]

    # 3. Add running sum S to all elements
    vpaddq %ymm1, %ymm5, %ymm5  # ymm5 += S

    # 4. Store
    vmovdqu %ymm5, (%rdx)

    # 5. Update S = last element
    vpermq $0xFF, %ymm5, %ymm1  # S = ymm5[3]

    add $32, %rsi
    add $32, %rdx
    dec %rdi
    jnz .Lvloop

.Ltail:
    # Extract running sum (vector -> GP for scalar tail)
    # r10 currently 0 unless vector loop ran; actually r10 wasn't updated.
    # We need to add ymm1 (which is broadcast of running sum) to r10,
    # OR just keep the running sum in GP entirely.
    # But ymm1 is broadcast of running sum, so grab that.

    vmovq %xmm1, %r10     # OK since vzeroupper later, ymm1 lower half is S broadcast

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
    pop %rbx
    ret
