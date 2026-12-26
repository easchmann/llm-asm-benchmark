    .globl sort8
    .type sort8, @function
sort8:
    push %r12
    # %rdi = n, %rsi = a
    shr $3, %rdi
    mov %rdi, %r12
    test %r12, %r12
    jz .done

.loop:
    # Load 8 64-bit ints
    movdqu (%rsi), %xmm0
    movdqu 16(%rsi), %xmm1
    movdqu 32(%rsi), %xmm2
    movdqu 48(%rsi), %xmm3

    # Step 1: CS(0,1), CS(2,3), CS(4,5), CS(6,7)
    # R0
    vpshufd $0x31, %xmm0, %xmm4
    vminsq %xmm0, %xmm4, %xmm5
    vmaxsq %xmm0, %xmm4, %xmm0 # xmm0 is now max
    # xmm5 is min, xmm0 is max
    # We want R0 = [min, max]
    # xmm5 = [min, min], xmm0 = [max, max]
    vpblendd $0x02, %xmm0, %xmm5, %xmm5 # xmm5 lane 1 becomes max, lane 0 is min
    # Wait, vpblendd $0x02, %src2, %src1, %dst
    # If I do vpblendd $0x02, %xmm0(max), %xmm5(min), %xmm5
    # Bit 1 set: dst[1] from xmm0 (max).
    # Bit 0 clear: dst[0] from xmm5 (min).
    # So xmm5 becomes [min, max].
    movdqa %xmm5, %xmm0
    # R1
    vpshufd $0x31, %xmm1, %xmm4
    vminsq %xmm1, %xmm4, %xmm5
    vmaxsq %xmm1, %xmm4, %xmm1
    vpblendd $0x02, %xmm1, %xmm5, %xmm5
    movdqa %xmm5, %xmm1
    # R2
    vpshufd $0x31, %xmm2, %xmm4
    vminsq %xmm2, %xmm4, %xmm5
    vmaxsq %xmm2, %xmm4, %xmm2
    vpblendd $0x02, %xmm2, %xmm5, %xmm5
    movdqa %xmm5, %xmm2
    # R3
    vpshufd $0x31, %xmm3, %xmm4
    vminsq %xmm3, %xmm4, %xmm5
    vmaxsq %xmm3, %xmm4, %xmm3
    vpblendd $0x02, %xmm3, %xmm5, %xmm5
    movdqa %xmm5, %xmm3

    # Step 2: CS(0,2), CS(1,3), CS(4,6), CS(5,7)
    # Aligned: R0 lane 0 vs R1 lane 0, R0 lane 1 vs R1 lane 1
    vminsq %xmm0, %xmm1, %xmm4
    vmaxsq %xmm0, %xmm1, %xmm5
    movdqa %xmm4, %xmm0
    movdqa %xmm5, %xmm1
    vminsq %xmm2, %xmm3, %xmm4
    vmaxsq %xmm2, %xmm3, %xmm5
    movdqa %xmm4, %xmm2
    movdqa %xmm5, %xmm3

    # Step 3: CS(0,4), CS(1,5), CS(2,6), CS(3,7)
    # Aligned: R0 vs R2, R1 vs R3
    vminsq %xmm0, %xmm2, %xmm4
    vmaxsq %xmm0, %xmm2, %xmm5
    movdqa %xmm4, %xmm0
    movdqa %xmm5, %xmm2
    vminsq %xmm1, %xmm3, %xmm4
    vmaxsq %xmm1, %xmm3, %xmm5
    movdqa %xmm4, %xmm1
    movdqa %xmm5, %xmm3

    # Step 4: CS(1,2), CS(5,6)
    # Misaligned: R0 lane 1 vs R1 lane 0
    vpshufd $0x31, %xmm1, %xmm4 # T1 = [e3, e2]
    vminsq %xmm0, %xmm4, %xmm5 # M1. Lane 1 is min(e1,e2)
    vmaxsq %xmm0, %xmm4, %xmm0 # X1. Lane 1 is max(e1,e2). (Reusing xmm0 as X1 temporarily, but we lose R0? No, we need R0 for update)
    # We need to update R0 lane 1 with M1 lane 1.
    vpblendd $0x02, %xmm5, %xmm0, %xmm0 # R0 lane 1 <- M1 lane 1. R0 lane 0 stays.
    # We need to update R1 lane 0 with X1 lane 1.
    # X1 is in %xmm0. Lane 1 is max(e1,e2).
    vpshufd $0x31, %xmm0, %xmm4 # T_x = [max(e1,e2), ...]
    vpblendd $0x01, %xmm4, %xmm1, %xmm1 # R1 lane 0 <- T_x lane 0.

    # CS(5,6): R2 lane 1 vs R3 lane 0
    vpshufd $0x31, %xmm3, %xmm4 # T3 = [e7, e6]
    vminsq %xmm2, %xmm4, %xmm5 # M1. Lane 1 is min(e5,e6)
    vmaxsq %xmm2, %xmm4, %xmm2 # X1. Lane 1 is max(e5,e6)
    vpblendd $0x02, %xmm5, %xmm2, %xmm2 # R2 lane 1 <- M1 lane 1
    vpshufd $0x31, %xmm2, %xmm4 # T_x = [max(e5,e6), ...]
    vpblendd $0x01, %xmm4, %xmm3, %xmm3 # R3 lane 0 <- T_x lane 0

    # Step 5: CS(0,2), CS(4,6)
    # Aligned: R0 lane 0 vs R1 lane 0
    vminsq %xmm0, %xmm1, %xmm4
    vmaxsq %xmm0, %xmm1, %xmm5
    movdqa %xmm4, %xmm0
    movdqa %xmm5, %xmm1
    vminsq %xmm2, %xmm3, %xmm4
    vmaxsq %xmm2, %xmm3, %xmm5
    movdqa %xmm4, %xmm2
    movdqa %xmm5, %xmm3

    # Step 6: CS(1,4), CS(3,6)
    # Misaligned: R0 lane 1 vs R2 lane 0
    vpshufd $0x31, %xmm2, %xmm4 # T2 = [e5, e4]
    vminsq %xmm0, %xmm4, %xmm5 # M1. Lane 1 is min(e1,e4)
    vmaxsq %xmm0, %xmm4, %xmm0 # X1. Lane 1 is max(e1,e4)
    vpblendd $0x02, %xmm5, %xmm0, %xmm0 # R0 lane 1 <- M1 lane 1
    vpshufd $0x31, %xmm0, %xmm4 # T_x = [max(e1,e4), ...]
    vpblendd $0x01, %xmm4, %xmm2, %xmm2 # R2 lane 0 <- T_x lane 0

    # CS(3,6): R1 lane 1 vs R3 lane 0
    vpshufd $0x31, %xmm3, %xmm4 # T3 = [e7, e6]
    vminsq %xmm1, %xmm4, %xmm5 # M1. Lane 1 is min(e3,e6)
    vmaxsq %xmm1, %xmm4, %xmm1 # X1. Lane 1 is max(e3,e6)
    vpblendd $0x02, %xmm5, %xmm1, %xmm1 # R1 lane 1 <- M1 lane 1
    vpshufd $0x31, %xmm1, %xmm4 # T_x = [max(e3,e6), ...]
    vpblendd $0x01, %xmm4, %xmm3, %xmm3 # R3 lane 0 <- T_x lane 0

    # Step 7: CS(2,4)
    # Aligned: R1 lane 0 vs R2 lane 0
    vminsq %xmm1, %xmm2, %xmm4
    vmaxsq %xmm1, %xmm2, %xmm5
    movdqa %xmm4, %xmm1
    movdqa %xmm5, %xmm2

    # Step 8: CS(1,2), CS(5,6)
    # Misaligned: R0 lane 1 vs R1 lane 0
    vpshufd $0x31, %xmm1, %xmm4 # T1 = [e3, e2]
    vminsq %xmm0, %xmm4, %xmm5 # M1. Lane 1 is min(e1,e2)
    vmaxsq %xmm0, %xmm4, %xmm0 # X1. Lane 1 is max(e1,e2)
    vpblendd $0x02, %xmm5, %xmm0, %xmm0 # R0 lane 1 <- M1 lane 1
    vpshufd $0x31, %xmm0, %xmm4 # T_x = [max(e1,e2), ...]
    vpblendd $0x01, %xmm4, %xmm1, %xmm1 # R1 lane 0 <- T_x lane 0

    # CS(5,6): R2 lane 1 vs R3 lane 0
    vpshufd $0x31, %xmm3, %xmm4 # T3 = [e7, e6]
    vminsq %xmm2, %xmm4, %xmm5 # M1. Lane 1 is min(e5,e6)
    vmaxsq %xmm2, %xmm4, %xmm2 # X1. Lane 1 is max(e5,e6)
    vpblendd $0x02, %xmm5, %xmm2, %xmm2 # R2 lane 1 <- M1 lane 1
    vpshufd $0x31, %xmm2, %xmm4 # T_x = [max(e5,e6), ...]
    vpblendd $0x01, %xmm4, %xmm3, %xmm3 # R3 lane 0 <- T_x lane 0

    # Store
    movdqu %xmm0, (%rsi)
    movdqu %xmm1, 16(%rsi)
    movdqu %xmm2, 32(%rsi)
    movdqu %xmm3, 48(%rsi)

    add $64, %rsi
    dec %r12
    jnz .loop

.done:
    pop %r12
    ret
