.globl atax
.text
.p2align 4
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq %r12
    pushq %r13

    testq %rsi, %rsi
    jle .Lskip_all

    # zero y[0..n-1]
    xorq %rax, %rax
.Lzero_y:
    movq $0, (%r8,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lzero_y

    testq %rdi, %rdi
    jle .Lskip_all

    xorq %r10, %r10        # r10 = i
.Lrow_loop:
    # compute tmp[i] = sum_j A[i*n+j] * x[j]
    movq %r10, %rax
    imulq %rsi, %rax
    leaq (%rdx,%rax,8), %r11   # r11 = pointer to A[i*n]

    xorpd %xmm0, %xmm0
    xorq %rax, %rax        # j = 0

    # vectorized sum using 2 doubles at a time (SSE2)
    movq %rsi, %r12
    andq $-2, %r12          # n rounded down to even
    testq %r12, %r12
    jz .Ltmp_scalar_init

.Ltmp_vec_loop:
    movupd (%r11,%rax,8), %xmm1
    movupd (%rcx,%rax,8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $2, %rax
    cmpq %r12, %rax
    jl .Ltmp_vec_loop

    haddpd %xmm0, %xmm0

.Ltmp_scalar_init:
    movsd %xmm0, %xmm3
.Ltmp_scalar_loop:
    cmpq %rsi, %rax
    jge .Ltmp_done
    movsd (%r11,%rax,8), %xmm1
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm3
    incq %rax
    jmp .Ltmp_scalar_loop

.Ltmp_done:
    movsd %xmm3, (%r9,%r10,8)   # tmp[i] = sum

    # y[j] += A[i*n+j] * tmp[i]
    movsd (%r9,%r10,8), %xmm4   # xmm4 = tmp[i]
    movddup %xmm4, %xmm4        # broadcast to both lanes

    xorq %rax, %rax
    testq %r12, %r12
    jz .Ly_scalar_init

.Ly_vec_loop:
    movupd (%r11,%rax,8), %xmm1
    mulpd %xmm4, %xmm1
    movupd (%r8,%rax,8), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%r8,%rax,8)
    addq $2, %rax
    cmpq %r12, %rax
    jl .Ly_vec_loop

.Ly_scalar_init:
.Ly_scalar_loop:
    cmpq %rsi, %rax
    jge .Ly_done
    movsd (%r11,%rax,8), %xmm1
    mulsd %xmm4, %xmm1
    movsd (%r8,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r8,%rax,8)
    incq %rax
    jmp .Ly_scalar_loop

.Ly_done:
    incq %r10
    cmpq %rdi, %r10
    jl .Lrow_loop

.Lskip_all:
    popq %r13
    popq %r12
    ret
