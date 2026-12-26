.code64
.text
.globl bicg
.type bicg, @function

bicg:
    # System V AMD64 ABI arguments:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r

    mov     r12, rdi            # m
    mov     r13, rsi            # n
    mov     r14, rdx            # A
    mov     r15, rcx            # s
    mov     rbx, r8             # q
    mov     r11, r9             # p
    mov     r10, [rsp+8]       # r

    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # ─── Zero s[0..m-1] ───────────────────────────────────────────
    vpxor   ymm0, ymm0, ymm0
    mov     rax, r12
    shr     rax, 2              # m / 4
    mov     rcx, r15            # rcx → s
.Lzero_vec:
    test    rax, rax
    jz      .Lzero_scalar
    vmovupd ymm0, (rcx)         # store zeros
    add     rcx, 32
    dec     rax
    jmp     .Lzero_vec
.Lzero_scalar:
    mov     rax, r12
    and     rax, 3
.Lzero_rem:
    test    rax, rax
    jz      .Lzero_done
    movsd   xmm0, (rcx)
    add     rcx, 8
    dec     rax
    jmp     .Lzero_rem
.Lzero_done:

    # ─── Main loop: for i = 0 to n-1 ──────────────────────────────
    xor     rax, rax            # i = 0
.Louter:
    cmp     rax, r13
    jge     .Louter_end

    # Broadcast r[i] into all lanes
    movsd   xmm0, (r10, rax, 8) # xmm0 = r[i]
    vmovddup ymm0, xmm0         # ymm0 = [r_i, r_i, r_i, r_i]

    # Dot-product accumulators
    vpxor   ymm1, ymm1, ymm1    # SIMD accumulator (4 lanes)
    vpxor   xmm6, xmm6, xmm6    # Scalar accumulator (remainder)

    # Compute row pointer: &A[i * m]
    mov     rcx, rax
    imul    rcx, r12            # rcx = i * m
    lea     rsi, [r14 + rcx*8] # rsi = &A[i*m]

    # Inner loop pointers
    mov     r8, r15            # → s
    mov     r9, r11            # → p

    # ─── Vector inner loop: 4 doubles per iteration ───────────────
    mov     rdx, r12
    shr     rdx, 2             # m / 4 iterations

.Linner_vec:
    test    rdx, rdx
    jz      .Linner_scalar

    vmovupd (rsi), ymm2        # ymm2 = A row segment

    # s[j..j+3] += r_i * A[j..j+3]
    vmulpd  ymm0, ymm2, ymm3  # ymm3 = r_i * A
    vaddpd  (r8), ymm3, ymm3  # ymm3 = s + r_i*A
    vmovupd ymm3, (r8)        # store back to s

    # dot += A[j..j+3] * p[j..j+3]
    vmulpd  (r9), ymm2, ymm4  # ymm4 = p * A
    vaddpd  ymm1, ymm4, ymm1  # ymm1 += ymm4

    add     rsi, 32
    add     r8, 32
    add     r9, 32
    dec     rdx
    jmp     .Linner_vec

    # ─── Scalar remainder: m % 4 elements ─────────────────────────
.Linner_scalar:
    mov     rdx, r12
    and     rdx, 3

.Linner_rem:
    test    rdx, rdx
    jz      .Linner_done

    movsd   (rsi), xmm2        # xmm2 = A[i*m + j]

    # s[j] += r_i * a
    movsd   xmm3, xmm0         # xmm3 = r_i
    mulsd   xmm2, xmm3         # xmm3 = r_i * a
    addsd   (r8), xmm3         # xmm3 = s[j] + r_i*a
    movsd   xmm3, (r8)         # s[j] = xmm3

    # dot += a * p[j]
    mulsd   (r9), xmm2         # xmm2 = a * p[j]
    addsd   xmm2, xmm6         # xmm6 += a*p[j]

    add     rsi, 8
    add     r8, 8
    add     r9, 8
    dec     rdx
    jmp     .Linner_rem

    # ─── Reduce and store q[i] ────────────────────────────────────
.Linner_done:
    # Reduce ymm1 = [d0, d1, d2, d3] to a single scalar
    vextractf128 xmm2, ymm1, 1    # xmm2 = [d2, d3]
    vaddpd     xmm2, xmm1, xmm2   # xmm2 = [d0+d2, d1+d3]
    vshufpd    xmm2, xmm2, xmm2, 1  # xmm2 = [d1+d3, d0+d2]
    vaddsd     xmm2, xmm2, xmm2     # xmm2 = total sum of 4

    addsd      xmm6, xmm2         # xmm6 = remainder + vector sum

    movsd      (rbx, rax, 8), xmm6  # q[i] = dot product

    inc     rax
    jmp     .Louter
.Louter_end:

    # ─── Epilogue ─────────────────────────────────────────────────
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
    .size bicg, .-bicg
