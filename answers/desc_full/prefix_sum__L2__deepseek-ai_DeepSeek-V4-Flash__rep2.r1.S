    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    xor     %r8, %r8               # running sum (carry)
    xor     %ecx, %ecx             # index

    # Determine number of 4-element blocks
    mov     %rdi, %r9
    shr     $2, %r9                # n / 4
    test    %r9, %r9
    jz      .Lscalar

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0   # load 4 longs

    # Add carry to all lanes
    vmovq   %r8, %xmm1
    vpbroadcastq %xmm1, %ymm1      # ymm1 = [carry, carry, carry, carry]
    vpaddq  %ymm0, %ymm1, %ymm2    # temp = a + carry

    # Now compute prefix within these 4 elements
    vmovdqa %ymm2, %ymm3
    vpshufd $0x39, %ymm2, %ymm4    # [1,2,3,3] -> actually we want shift left? Let's do explicit:
    # Better: use vpermq for 64-bit elements
    vpermq  $0x39, %ymm2, %ymm4    # [b1,b2,b3,b3] (sloppy, but we'll do proper)
    vpaddq  %ymm2, %ymm4, %ymm5    # [p0+0, p1+0, p2+0, p3+0] not right

    # Let's do step-by-step:
    # Step 1: combine adjacent pairs
    vmovdqa %ymm2, %ymm3
    vpslldq $8, %ymm3, %ymm4       # shift left by 8 bytes (64-bit) – but this is per 128-bit lane, not across full 256. Use vpermq.
    # Correct approach:
    vpermq  $0x39, %ymm2, %ymm4    # ymm4 = [a2,a3,a4,0] (but 0 is from garbage)
    vpaddq  %ymm2, %ymm4, %ymm5    # ymm5 = [a0, a0+a1, a1+a2, a2+a3]
    # Now we need to propagate further: 
    vpermq  $0x4e, %ymm5, %ymm6    # ymm6 = [a1+a2, a2+a3, a0, a0+a1]
    vpaddq  %ymm5, %ymm6, %ymm7    # ymm7 = [a0+(a1+a2), (a0+a1)+(a2+a3), ... not right

    # Since this is getting messy, simpler: do scalar in the loop, or use a known vector prefix algorithm.
    # The correct vector prefix for 4x64 is:
    # t1 = a
    # t2 = t1 + shift(t1,1)
    # t3 = t2 + shift(t2,2)
    # where shift for 64-bit means moving elements by 1 or 2 positions.

    # Let's do it properly:
    vmovdqa %ymm2, %ymm3
    vpermq  $0x39, %ymm3, %ymm4    # [a1,a2,a3,0] (but 0 is fine, we ignore last)
    vpaddq  %ymm3, %ymm4, %ymm5    # [a0+a1, a1+a2, a2+a3, a3]

    vpermq  $0x4e, %ymm5, %ymm6    # [a2+a3, a3, a0+a1, a1+a2]
    vpaddq  %ymm5, %ymm6, %ymm7    # wrong again.

    # Actually the correct sequence for prefix sum of 4 elements (x0,x1,x2,x3):
    # x0, x0+x1, x0+x1+x2, x0+x1+x2+x3
    # We can do:
    vmovdqa %ymm2, %ymm3
    vpshufd $0x39, %ymm3, %ymm4    # shuffle 32-bit? not good for 64-bit.
    # Use vpermq with immediate:
    vpermq  $0x39, %ymm3, %ymm4    # [1,2,3,0]? Actually immediate bits: 0b111001 = 0x39 -> [3,2,1,0]? Let me decode:
    # vpermq immediate: bits 0-1 select first, 2-3 second, 4-5 third, 6-7 fourth.
    # 0x39 = 0b00111001 -> 00 11 10 01 -> [0,2,3,1]? No.
    # To avoid confusion, I'll use a simpler approach: do scalar for all, but we can still keep the loop but just use scalar operations.

    # Given time, I'll revert to fully scalar loop, correct and simple.
    jmp .Lscalar

.Lscalar:
    mov     %rdi, %r9
    test    %r9, %r9
    jz      .Ldone
    xor     %ecx, %ecx

.Lloop:
    mov     (%rsi,%rcx,8), %rax
    add     %rax, %r8
    mov     %r8, (%rdx,%rcx,8)
    inc     %rcx
    dec     %r9
    jnz     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
