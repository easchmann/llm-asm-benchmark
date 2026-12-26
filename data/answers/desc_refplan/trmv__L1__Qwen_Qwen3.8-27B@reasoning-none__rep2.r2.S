.text
.globl trmv
.type trmv, @function

trmv:
    # System V: rdi=n, rsi=L, rdx=x, rcx=y
    mov     r12, rdi          # r12 = n
    xor     r8, r8            # r8 = row index i
    imul    r13, rdi, 8       # r13 = 8*n (row stride in bytes)

    test    r12, r12
    jle     .done

.row_loop:
    # i = r8
    lea     r9, [r8 + 1]      # r9 = i+1 = number of elements in this row (j=0..i)

    # r11 = largest multiple of 4 <= r9
    mov     r11, r9
    and     r11, -4

    # ymm0 accumulator
    vpxor   ymm0, ymm0, ymm0

    # Pointers for vector part
    mov     r14, rsi          # r14 = &L[i][0]
    mov     r15, rdx          # r15 = &x[0]

    # Vector loop counter
    mov     r10, r11

    test    r10, r10
    jz      .vec_done

.vec_loop:
    vmovupd ymm1, (r14)
    vmulupd ymm1, ymm1, (r15)
    vaddpd  ymm0, ymm0, ymm1

    add     r14, 32
    add     r15, 32
    sub     r10, 4

    test    r10, r10
    jnz     .vec_loop

.vec_done:
    # Reduce ymm0 to scalar in xmm1
    vmovdqu xmm1, ymm0
    vextractf128 xmm2, ymm0, 1
    addpd   xmm1, xmm2

    # Horizontal add of the two doubles in xmm1
    movaps  xmm2, xmm1
    shufps  xmm2, xmm2, 0x1
    addpd   xmm1, xmm2

    # Scalar tail: j from r11 to i (i.e., r9 - r11 elements)
    lea     r14, [rsi + r11*8]
    lea     r15, [rdx + r11*8]
    sub     r10, r11, r9      # wait, we need r9 - r11
    # Let me redo: lea r10, [r9 - r11]
    lea     r10, [r9 - r11]

    test    r10, r10
    jz      .store_y

.scalar_loop:
    movsd   xmm2, (r14)
    mulsd   xmm2, xmm2, (r15)
    addsd   xmm1, xmm2

    add     r14, 8
    add     r15, 8
    dec     r10

    test    r10, r10
    jnz     .scalar_loop

.store_y:
    movsd   (rcx), xmm1

    # Next row
    inc     r8
    add     rcx, 8
    add     rsi, r13

    cmp     r8, r12
    jb      .row_loop

.done:
    vzeroupper
    ret

.size trmv, .-trmv
