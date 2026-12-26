.code64
.text
.globl bicg
.type bicg, @function

bicg:
    mov     8(%rsp), %r10       # r (7th arg, read before stack changes)
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # s
    mov     %r8, %rbx           # q
    mov     %r9, %r11           # p

    # ─── Zero s[0..m-1] ───────────────────────────────────────────
    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r12, %rax
    shr     $2, %rax            # m / 4
    mov     %r15, %rcx          # rcx -> s
.Lzero_vec:
    test    %rax, %rax
    jz      .Lzero_scalar
    vmovupd %ymm0, (%rcx)       # store 32 bytes of zeros
    add     $32, %rcx
    dec     %rax
    jmp     .Lzero_vec
.Lzero_scalar:
    mov     %r12, %rax
    and     $3, %rax
.Lzero_rem:
    test    %rax, %rax
    jz      .Lzero_done
    movsd   %xmm0, (%rcx)       # store one zero double
    add     $8, %rcx
    dec     %rax
    jmp     .Lzero_rem
.Lzero_done:

    # ─── Main loop: for i = 0 to n-1 ──────────────────────────────
    xor     %rax, %rax          # i = 0
.Louter:
    cmp     %r13, %rax
    jge     .Louter_end

    # Broadcast r[i] into all 256-bit lanes
    movsd   (%r10, %rax, 8), %xmm0       # xmm0 = r[i]
    vbroadcastsd %xmm0, %ymm0            # ymm0 = [r_i, r_i, r_i, r_i]

    # Dot-product accumulators
    vpxor   %ymm1, %ymm1, %ymm1          # SIMD accumulator (4 lanes)
    vpxor   %xmm6, %xmm6, %xmm6          # Scalar accumulator (remainder)

    # Compute row pointer: &A[i * m]
    mov     %rax, %rcx
    imul    %r12, %rcx                   # rcx = i * m
    lea     (%r14, %rcx, 8), %rsi        # rsi = &A[i*m]

    # Inner loop pointers
    mov     %r15, %r8                    # -> s
    mov     %r11, %r9                    # -> p

    # ─── Vector inner loop: 4 doubles per iteration ───────────────
    mov     %r12, %rdx
    shr     $2, %rdx                     # m / 4 iterations

.Linner_vec:
    test    %rdx, %rdx
    jz      .Linner_scalar

    vmovupd (%rsi), %ymm2                # ymm2 = A[i*m + j .. j+3]

    # s[j..j+3] += r_i * A[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm3         # ymm3 = r_i * A
    vmovupd (%r8), %ymm5                 # ymm5 = s[j..j+3]
    vaddpd  %ymm3, %ymm5, %ymm3         # ymm3 = ymm3 + s
    vmovupd %ymm3, (%r8)                # store back to s

    # dot += A[j..j+3] * p[j..j+3]
    vmovupd (%r9), %ymm5                 # ymm5 = p[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm4         # ymm4 = A * p
    vaddpd  %ymm4, %ymm1, %ymm1         # ymm1 += ymm4

    add     $32, %rsi
    add     $32, %r8
    add     $32, %r9
    dec     %rdx
    jmp     .Linner_vec

    # ─── Scalar remainder: m % 4 elements ─────────────────────────
.Linner_scalar:
    mov     %r12, %rdx
    and     $3, %rdx

.Linner_rem:
    test    %rdx, %rdx
    jz      .Linner_done

    movsd   (%rsi), %xmm2                # xmm2 = A[i*m + j]
    movsd   %xmm2, %xmm3                 # xmm3 = A (copy for second use)
    mulsd   %xmm0, %xmm2                 # xmm2 = r_i * a
    addsd   (%r8), %xmm2                 # xmm2 = s[j] + r_i*a
    movsd   %xmm2, (%r8)                 # s[j] = xmm2

    mulsd   (%r9), %xmm3                 # xmm3 = p[j] * a
    addsd   %xmm3, %xmm6                 # xmm6 += p[j] * a

    add     $8, %rsi
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jmp     .Linner_rem

    # ─── Reduce ymm1 and store q[i] ───────────────────────────────
.Linner_done:
    # Reduce ymm1 = [d0, d1, d2, d3] to a single scalar
    vextractf128 $1, %ymm1, %xmm2        # xmm2 = [d2, d3]
    vaddpd     %xmm1, %xmm2, %xmm2       # xmm2 = [d0+d2, d1+d3]
    movhlps    %xmm2, %xmm1              # xmm1[0] = d1+d3
    addsd      %xmm1, %xmm2              # xmm2[0] = (d0+d2) + (d1+d3)

    addsd      %xmm2, %xmm6              # xmm6 = remainder + vector sum

    movsd      %xmm6, (%rbx, %rax, 8)    # q[i] = dot product

    inc        %rax
    jmp        .Louter
.Louter_end:

    # ─── Epilogue ─────────────────────────────────────────────────
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size bicg, .-bicg
