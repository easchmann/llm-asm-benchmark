.text
.global trmv
.type trmv, @function
trmv:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)

    test    %rdi, %rdi
    je      .L_return

    xor     %rax, %rax                # i = 0

.L_outer_loop:
    # y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = vector accumulator (4 doubles)

    # r8 = &L[i * n]
    imul    %rdi, %rax, %r8
    add     %rsi, %r8
    xor     %r9, %r9                  # j = 0

    # Vectorized inner loop: process 4 elements per iteration
    # Loop count = (i + 1) / 4
    lea     1(%rax), %r10
    shr     $2, %r10
    test    %r10, %r10
    je      .L_scalar_loop

.L_vector_loop:
    vmovupd (%r8,%r9,8), %ymm1        # Load 4 elements from L
    vmovupd (%rdx,%r9,8), %ymm2       # Load 4 elements from x
    vfmadd231pd %ymm1, %ymm2, %ymm0   # acc += L * x
    add     $4, %r9
    dec     %r10
    jne     .L_vector_loop

    # Horizontal sum of ymm0 (4 elements) -> xmm0 (low 64 bits)
    # 1. Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [a0+a2, a1+a3]
    # 2. Swap halves of xmm0 and add
    vpermilpd $0xb, %xmm0, %xmm1      # xmm1 = [a1+a3, a0+a2] (swap 64-bit elements)
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] = a0+a1+a2+a3

.L_scalar_loop:
    # Process remaining elements j = r9 ... i
    cmp     %rax, %r9
    jg      .L_store_result           # if j > i, done

.L_scalar_loop_body:
    vmovsd  (%r8,%r9,8), %xmm1        # Load L element
    vmovsd  (%rdx,%r9,8), %xmm2       # Load x element
    vmulsd  %xmm2, %xmm1, %xmm1       # Multiply
    vaddsd  %xmm1, %xmm0, %xmm0       # Accumulate into low 64 bits of xmm0
    inc     %r9
    cmp     %rax, %r9
    jle     .L_scalar_loop_body

.L_store_result:
    vmovsd  %xmm0, (%rcx,%rax,8)      # Store y[i]

    inc     %rax
    cmp     %rax, %rdi
    jne     .L_outer_loop

.L_return:
    vzeroupper
    ret
.size trmv, .-trmv
