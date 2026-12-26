.globl gemm
.text

gemm:
    pushq %rbx
    vzeroupper

    # Preserve alpha and beta in xmm8, xmm9 (caller-saved, safe to use)
    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # rbx = nj & ~7  (vector count for 4 doubles each)
    movq %rsi, %rbx
    andq $-4, %rbx

    # zero remaining registers we need
    xorl %eax, %eax

    # Scale C row by beta
.Lrow_loop:
    # Let rcx = C row, r8 = A row
    # j = 0
    xorl %eax, %eax

    # Vector part: j < rbx step 4
    cmpq %rbx, %rax
    jge .Lscalar_init

.Lvec_scale:
    vmovapd (%rcx,%rax,8), %ymm3
    vmulpd %ymm9, %ymm3, %ymm3
    vmovapd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lvec_scale

.Lscalar_init:
    # Scalar part: for j = rax to nj-1
    cmpq %rsi, %rax
    jge .Lk_loop

.Lscalar_scale:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm9, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lscalar_scale

.Lk_loop:
    # k loop: r11 = k, r10 points to B row k
    xorl %r11d, %r11d
    movq %r9, %r10     # r10 = B

.Lk_iter:
    cmpq %rdx, %r11
    jge .Lrow_done

    # s = alpha * A[i][k]
    movsd (%r8,%r11,8), %xmm0
    mulsd %xmm8, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # column loop
    xorl %eax, %eax

    # Vector part
    cmpq %rbx, %rax
    jge .Lk_scalar

.Lk_vec:
    vmovapd (%r10,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovapd (%rcx,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovapd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lk_vec

.Lk_scalar:
    cmpq %rsi, %rax
    jge .Lk_next

.Lk_scalar_loop:
    movsd (%r10,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rcx,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lk_scalar_loop

.Lk_next:
    # advance r10 by 8*nj
    leaq (%r10,%rsi,8), %r10
    incq %r11
    jmp .Lk_iter

.Lrow_done:
    # next row: C += 8*nj, A += 8*nk
    leaq (%rcx,%rsi,8), %rcx
    leaq (%r8,%rdx,8), %r8
    decq %rdi
    jnz .Lrow_loop

    vzeroupper
    popq %rbx
    ret
