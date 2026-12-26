    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # rdi = n, rsi = alpha, rdx = beta
    # rcx = A, r8 = B, r9 = tmp
    # stack: x at 8(%rsp), y at 16(%rsp)
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # align stack

    mov     %rdi, %r15        # n
    mov     %rcx, %r12        # A
    mov     %r8, %r13         # B
    mov     %r9, %r14         # tmp
    mov     40(%rsp), %rbx    # x  (after 6 pushes + 8 sub = 56 bytes, offset from original rsp)
    mov     48(%rsp), %rbp    # y

    # alpha and beta are in xmm0 and xmm1
    vbroadcastsd %xmm0, %ymm8   # ymm8 = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm1, %ymm9   # ymm9 = {beta, beta, beta, beta}

    xor     %r10, %r10        # i = 0

.Louter:
    cmp     %r15, %r10
    jge     .Ldone

    # Initialize tmp[i] = 0, y[i] = 0
    vxorpd  %ymm10, %ymm10, %ymm10   # tmp accum
    vxorpd  %ymm11, %ymm11, %ymm11   # y accum

    xor     %r11, %r11        # j = 0
    mov     %r10, %rax
    imul    %r15, %rax        # i*n

.Linner:
    cmp     %r15, %r11
    jge     .Linner_done

    # Check if we can do 4 elements at once
    lea     4(%r11), %rcx
    cmp     %r15, %rcx
    jg      .Lscalar_loop

    # Vectorized 4 elements
    mov     %rax, %rdx
    add     %r11, %rdx        # A index = i*n + j
    lea     (%r13,%rdx,8), %rsi  # B[i*n+j]
    lea     (%r12,%rdx,8), %rdi  # A[i*n+j]

    vmovupd (%rdi), %ymm0          # A[i][j..j+3]
    vmovupd (%rsi), %ymm1          # B[i][j..j+3]
    vmovupd (%rbx,%r11,8), %ymm2   # x[j..j+3]

    vmulpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm1, %ymm11, %ymm11

    add     $4, %r11
    add     $4, %rax           # keep row index in rax
    jmp     .Linner

.Lscalar_loop:
    # Handle remaining elements (0-3)
    cmp     %r15, %r11
    jge     .Linner_done
    mov     %rax, %rdx
    add     %r11, %rdx
    vmovsd  (%r12,%rdx,8), %xmm0
    vmovsd  (%r13,%rdx,8), %xmm1
    vmovsd  (%rbx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm10, %xmm10
    vaddsd  %xmm1, %xmm11, %xmm11
    inc     %r11
    jmp     .Lscalar_loop

.Linner_done:
    # Reduce accumulators
    vextractf128 $1, %ymm10, %xmm0
    vaddpd  %xmm0, %xmm10, %xmm10
    vpermilpd $1, %xmm10, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10

    vextractf128 $1, %ymm11, %xmm0
    vaddpd  %xmm0, %xmm11, %xmm11
    vpermilpd $1, %xmm11, %xmm0
    vaddsd  %xmm0, %xmm11, %xmm11

    # tmp[i] = alpha * tmp[i] + beta * y[i]
    vmovsd  %xmm10, (%r14,%r10,8)    # store tmp[i]
    vmovapd %xmm11, %xmm0            # copy y[i] to xmm0 (use vmovapd for register move)
    vmulsd  %xmm8, %xmm10, %xmm10    # alpha * tmp[i]
    vmulsd  %xmm9, %xmm0, %xmm0      # beta * y[i]
    vaddsd  %xmm0, %xmm10, %xmm10    # alpha*tmp + beta*y
    vmovsd  %xmm10, (%rbp,%r10,8)    # store y[i]

    inc     %r10
    jmp     .Louter

.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   gesummv, .-gesummv
