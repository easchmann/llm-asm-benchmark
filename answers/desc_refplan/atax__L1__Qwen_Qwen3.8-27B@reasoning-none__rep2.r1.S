    .globl atax
    .text
    .p2align 4
    .type atax, @function

atax:
    # Arguments (System V, x86-64):
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp
    #
    # Register plan:
    #   rdi = m (outer loop counter, decremented)
    #   rsi = n
    #   rdx = current row pointer of A (advances by 8*n each iteration)
    #   rcx = x (constant)
    #   r8  = y (constant)
    #   r9  = tmp pointer (advances by 8 each iteration)
    #   r10 = column index j (inner loop)
    #   r11 = n & ~3 (vector part length)
    #   r12 = 8*n (row stride in bytes)

    # r12 = 8*n
    mov     r12, rsi
    shl     r12, 3

    # r11 = n & ~3
    mov     r11, rsi
    and     r11, -4

    # -------------------------------------------------------
    # Step 1: Clear y to zeros
    # -------------------------------------------------------
    xor     r10d, r10d
    # zero vector
    vpxor   ymm0, ymm0, ymm0

.Lclear_y_vec:
    cmp     r10, r11
    jge     .Lclear_y_vec_done
    vmovupd ymmword [r8 + r10*8], ymm0
    add     r10, 4
    jmp     .Lclear_y_vec
.Lclear_y_vec_done:

    # Scalar tail: from r10 (=r11) to n-1
    # r10 currently holds r11
.Lclear_y_scalar:
    cmp     r10, rsi
    jge     .Lclear_y_done
    vmovsd  qword [r8 + r10*8], xmm0   # xmm0 lower 32 bits are 0, but let's be explicit
    # Actually, we need to zero the scalar. Let's use a proper zero.
    # vmovsd from xmm0 works if xmm0 is zero. ymm0 is zero, so xmm0 (lower) is zero.
    add     r10, 1
    jmp     .Lclear_y_scalar
.Lclear_y_done:

    # -------------------------------------------------------
    # Step 2: Outer loop over rows
    # rdi = m (remaining rows)
    # -------------------------------------------------------
.Lrow_loop:
    test    rdi, rdi
    je      .Ldone

    # -------------------------------------------------------
    # (a) Dot product: tmp[i] = sum_j A[i][j] * x[j]
    # -------------------------------------------------------
    xor     r10d, r10d
    vpxor   ymm0, ymm0, ymm0   # accumulator for dot product

.Ldot_vec:
    cmp     r10, r11
    jge     .Ldot_vec_done
    # Load 4 elements of A row
    vmovupd ymm1, ymmword [rdx + r10*8]
    # Load 4 elements of x
    vmovupd ymm2, ymmword [rcx + r10*8]
    vmulpd  ymm2, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm2
    add     r10, 4
    jmp     .Ldot_vec
.Ldot_vec_done:

    # Scalar tail for dot product
.Ldot_scalar:
    cmp     r10, rsi
    jge     .Ldot_done
    vmulsd  xmm1, qword [rdx + r10*8], qword [rcx + r10*8]
    vaddsd  xmm0, xmm0, xmm1
    add     r10, 1
    jmp     .Ldot_scalar
.Ldot_done:

    # Now ymm0 has partial sums in 4 lanes.
    # Reduce: add upper 128 to lower 128, then the two 64-bit halves.
    # ymm0: [d0, d1, d2, d3]
    # Add d2+d0 -> d0, d3+d1 -> d1? No, horizontal add.
    # haddpd or manually:
    # Let's do:
    # xmm1 = xmm0 upper 128 bits
    vmovhps xmm1, ymm0        # xmm1 = [d2, d3]
    vaddpd  xmm0, xmm0, xmm1  # xmm0 = [d0+d2, d1+d3]
    # Now add the two double words in xmm0
    vextractf128 xmm1, ymm0, 1  # not needed, we already have in xmm0
    # Actually after vaddpd, xmm0 has [d0+d2, d1+d3]
    # We need to add these two.
    # Use haddpd or just:
    # Extract upper double and add
    vpermilpd xmm1, xmm0, 1   # swap lanes? No.
    # Simpler: 
    # xmm1 = upper double of xmm0
    vextractf128 xmm1, ymm0, 1  # This gets upper 128 of ymm0, but we only modified xmm0 part
    # Let's do it differently. After vaddpd, the result is in xmm0 (and ymm0 upper is undefined-ish, but we only care about xmm0).
    # Actually vaddpd on xmm0+xmm1 modifies xmm0.
    # Let's use:
    #   vextractf128 xmm1, ymm0, 1  before the add? No.
    
    # Let me redo the reduction properly.
    # ymm0 has [s0, s1, s2, s3]
    # We want s0+s1+s2+s3.
    
    # xmm1 = [s2, s3]
    vmovhps xmm1, ymm0
    # xmm0 = [s0+s2, s1+s3]
    vaddpd xmm0, xmm0, xmm1
    # Now xmm0 = [a, b] where a=s0+s2, b=s1+s3
    # We need a+b.
    # Extract b and add to a.
    # vpermilpd xmm1, xmm0, 1 -> [b, b]? No, permilpd permutes the two doubles.
    # With imm=1, it swaps the two doubles: [b, a]? No, permilpd 1 means: for each lane, swap? 
    # Actually vpermilpd xmm1, xmm0, 1 selects: lane0 gets lane1 of source, lane1 gets lane1 of source? No.
    # Let's just use:
    #   vextractf128 doesn't help for within-xmm.
    #   Use: vextractf64x2? No.
    #   Simplest: 
    #     xmm1 = xmm0 with high double
    #     We can use: vshufpd or just load.
    #   Let's do:
    #     vpermilpd xmm1, xmm0, 1  -> this gives [lane1, lane1]? 
    #     From Intel: VPERMILPD VEX.128.66.0F3A0F /0
    #     imm8 bit 1:0 for lane 0, bit 3:2 for lane 1.
    #     imm=1 = 0000 0001: lane0 from source lane0, lane1 from source lane1. That's identity.
    #     imm=5 = 0000 0101: lane0 from source lane1, lane1 from source lane1.
    #     So vpermilpd xmm1, xmm0, 5 gives [b, b].
    #     Then vaddpd xmm0, xmm0, xmm1 -> [a+b, b+b]. Not quite.
    #     
    # Alternative: use vaddpd with a mask or just:
    #   xmm1 = 0, load high double
    #   Let's just do:
    #     vextractf128 doesn't work within xmm.
    #     Use: 
    #       vmovhlps xmm1, xmm0, xmm0  -> [b, b]
    #       vaddsd xmm0, xmm0, xmm1    -> [a+b, b+b]  (only low is needed)
    #     That works!

    vmovhlps xmm1, xmm0, xmm0   # xmm1 = [b, b]
    vaddsd  xmm0, xmm0, xmm1    # xmm0 low = a+b

    # Store result to tmp[i]
    vmovsd  qword [r9], xmm0
    add     r9, 8

    # -------------------------------------------------------
    # (c) Update y[j] += A[i][j] * tmp[i]
    # -------------------------------------------------------
    # Load tmp[i] (just stored) and broadcast
    vmovsd  xmm1, qword [r9 - 8]  # tmp[i]
    vbroadcastsd ymm1, xmm1       # ymm1 = [s, s, s, s]

    xor     r10d, r10d

.Lupdate_y_vec:
    cmp     r10, r11
    jge     .Lupdate_y_vec_done
    # Load A[i][j..j+3]
    vmovupd ymm2, ymmword [rdx + r10*8]
    vmulpd  ymm2, ymm2, ymm1     # ymm2 = A[i][j..j+3] * s
    # Load y[j..j+3], add, store
    vmovupd ymm3, ymmword [r8 + r10*8]
    vaddpd  ymm3, ymm3, ymm2
    vmovupd ymmword [r8 + r10*8], ymm3
    add     r10, 4
    jmp     .Lupdate_y_vec
.Lupdate_y_vec_done:

.Lupdate_y_scalar:
    cmp     r10, rsi
    jge     .Lupdate_y_done
    vmulsd  xmm2, qword [rdx + r10*8], qword [r9 - 8]
    vaddsd  xmm3, qword [r8 + r10*8], xmm2
    vmovsd  qword [r8 + r10*8], xmm3
    add     r10, 1
    jmp     .Lupdate_y_scalar
.Lupdate_y_done:

    # -------------------------------------------------------
    # Advance row pointers and loop
    # -------------------------------------------------------
    add     rdx, r12    # next row
    dec     rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size atax, .-atax
