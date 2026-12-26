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
    vmovupd ymmword ptr [r8 + r10*8], ymm0
    add     r10, 4
    jmp     .Lclear_y_vec
.Lclear_y_vec_done:

    # Scalar tail: from r10 (=r11) to n-1
    # r10 currently holds r11
.Lclear_y_scalar:
    cmp     r10, rsi
    jge     .Lclear_y_done
    vmovsd  qword ptr [r8 + r10*8], xmm0   # xmm0 lower 32 bits are 0, but let's be explicit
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
    vmovupd ymm1, ymmword ptr [rdx + r10*8]
    # Load 4 elements of x
    vmovupd ymm2, ymmword ptr [rcx + r10*8]
    vmulpd  ymm2, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm2
    add     r10, 4
    jmp     .Ldot_vec
.Ldot_vec_done:

    # Scalar tail for dot product
.Ldot_scalar:
    cmp     r10, rsi
    jge     .Ldot_done
    vmulsd  xmm1, xmmword ptr [rdx + r10*8], xmmword ptr [rcx + r10*8]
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
    # Now xmm0 = [a, b] where a=d0+d2, b=d1+d3
    # We need a+b.
    vmovhlps xmm1, xmm0, xmm0   # xmm1 = [b, b]
    vaddsd  xmm0, xmm0, xmm1    # xmm0 low = a+b

    # Store result to tmp[i]
    vmovsd  qword ptr [r9], xmm0
    add     r9, 8

    # -------------------------------------------------------
    # (c) Update y[j] += A[i][j] * tmp[i]
    # -------------------------------------------------------
    # Load tmp[i] (just stored) and broadcast
    vmovsd  xmm1, qword ptr [r9 - 8]  # tmp[i]
    vbroadcastsd ymm1, xmm1           # ymm1 = [s, s, s, s]

    xor     r10d, r10d

.Lupdate_y_vec:
    cmp     r10, r11
    jge     .Lupdate_y_vec_done
    # Load A[i][j..j+3]
    vmovupd ymm2, ymmword ptr [rdx + r10*8]
    vmulpd  ymm2, ymm2, ymm1     # ymm2 = A[i][j..j+3] * s
    # Load y[j..j+3], add, store
    vmovupd ymm3, ymmword ptr [r8 + r10*8]
    vaddpd  ymm3, ymm3, ymm2
    vmovupd ymmword ptr [r8 + r10*8], ymm3
    add     r10, 4
    jmp     .Lupdate_y_vec
.Lupdate_y_vec_done:

.Lupdate_y_scalar:
    cmp     r10, rsi
    jge     .Lupdate_y_done
    vmulsd  xmm2, xmmword ptr [rdx + r10*8], xmmword ptr [r9 - 8]
    vaddsd  xmm3, xmmword ptr [r8 + r10*8], xmm2
    vmovsd  qword ptr [r8 + r10*8], xmm3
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
