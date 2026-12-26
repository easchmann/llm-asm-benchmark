    .text
    .globl cg
    .type cg, @function
    .align 16

cg:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbp
    pushq   %rbx
    subq    $64, %rsp
    
    movq    %rdi, %r14
    movq    %rsi, %r13
    movq    %rdx, %r12
    movq    %rcx, %rbx
    movq    %r8, %rbp
    movq    %r9, %r15
    movq    120(%rsp), %r10
    
    # r14 = nx, r13 = ny, r12 = nz, rbx = iters, rbp = b, r15 = x, r10 = work
    
    # n = nx * ny * nz
    movq    %r14, %rax
    imulq   %r13, %rax
    imulq   %r12, %rax
    movq    %rax, %r11
    
    # ny * nz
    movq    %r13, %rcx
    imulq   %r12, %rcx
    movq    %rcx, %r8
    
    # r = work, p = work + n, q = work + 2*n
    movq    %r10, %r10            # r = work
    leaq    (%r10, %r11, 8), %rsi # p = work + n*8
    # q = work + 2*n*8 = work + 16*n
    # Use two-step: q = p + n*8
    leaq    (%rsi, %r11, 8), %r9  # q = work + 16*n
    
    # apply(x, q): compute q[c] = 6*u[c] - neighbors
    xorq    %rax, %rax
.L1_out:
    xorq    %rcx, %rcx
.L1_mid:
    xorq    %rdx, %rdx
.L1_in:
    # c = (i * ny + j) * nz + k
    movq    %rax, %rdi
    imulq   %r13, %rdi
    addq    %rcx, %rdi
    imulq   %r12, %rdi
    addq    %rdx, %rdi
    
    # Load u[c] and multiply by 6.0
    leaq    (%r15, %rdi, 8), %r11
    movsd   (%r11), %xmm0
    movsd   .LC6(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    
    # if (i > 0) s -= u[c - ny*nz]
    cmpq    $0, %rax
    jle     .L1_a
    movq    %rdi, %r11
    subq    %r8, %r11
    leaq    (%r15, %r11, 8), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.L1_a:
    # if (i < nx - 1) s -= u[c + ny*nz]
    cmpq    %r14, %rax
    jge     .L1_b
    movq    %rdi, %r11
    addq    %r8, %r11
    leaq    (%r15, %r11, 8), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.L1_b:
    # if (j > 0) s -= u[c - nz]
    cmpq    $0, %rcx
    jle     .L1_c
    movq    %rdi, %r11
    subq    %r12, %r11
    leaq    (%r15, %r11, 8), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.L1_c:
    # if (j < ny - 1) s -= u[c + nz]
    cmpq    %r13, %rcx
    jge     .L1_d
    movq    %rdi, %r11
    addq    %r12, %r11
    leaq    (%r15, %r11, 8), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.L1_d:
    # if (k > 0) s -= u[c - 1]
    cmpq    $0, %rdx
    jle     .L1_e
    movq    %rdi, %r11
    subq    $1, %r11
    leaq    (%r15, %r11, 8), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.L1_e:
    # if (k < nz - 1) s -= u[c + 1]
    cmpq    %r12, %rdx
    jge     .L1_f
    movq    %rdi, %r11
    addq    $1, %r11
    leaq    (%r15, %r11, 8), %r11
    movsd   (%r11), %xmm1
    subsd   %xmm1, %xmm0
.L1_f:
    # v[c] = s
    leaq    (%r9, %rdi, 8), %r11
    movsd   %xmm0, (%r11)
    
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .L1_in
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L1_mid
    incq    %rax
    cmpq    %r14, %rax
    jl      .L1_out
    
    # r[i] = b[i] - q[i], p[i] = r[i]
    xorq    %rax, %rax
.Lrp:
    leaq    (%rbp, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    leaq    (%r9, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
    leaq    (%r10, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    leaq    (%rsi, %rax, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rax
    cmpq    %r11, %rax
    jl      .Lrp
    
    # rr = dot(r, r)
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Ld0:
    leaq    (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r11, %rax
    jl      .Ld0
    movsd   %xmm0, 24(%rsp)
    
    cmpq    $0, %rbx
    je      .Ldone
    
    # Main loop
.Lml:
    # apply(p, q)
    xorq    %rax, %rax
.L2_out:
    xorq    %rcx, %rcx
.L2_mid:
    xorq    %rdx, %rdx
.L2_in:
    # c = (i * ny + j) * nz + k
    movq    %rax, %r11
    imulq   %r13, %r11
    addq    %rcx, %r11
    imulq   %r12, %r11
    addq    %rdx, %r11
    
    # Load u[c] and multiply by 6.0
    leaq    (%rsi, %r11, 8), %rdi
    movsd   (%rdi), %xmm0
    movsd   .LC6(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    
    # if (i > 0) s -= u[c - ny*nz]
    cmpq    $0, %rax
    jle     .L2_a
    movq    %r11, %rdi
    subq    %r8, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
.L2_a:
    # if (i < nx - 1) s -= u[c + ny*nz]
    cmpq    %r14, %rax
    jge     .L2_b
    movq    %r11, %rdi
    addq    %r8, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
.L2_b:
    # if (j > 0) s -= u[c - nz]
    cmpq    $0, %rcx
    jle     .L2_c
    movq    %r11, %rdi
    subq    %r12, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
.L2_c:
    # if (j < ny - 1) s -= u[c + nz]
    cmpq    %r13, %rcx
    jge     .L2_d
    movq    %r11, %rdi
    addq    %r12, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
.L2_d:
    # if (k > 0) s -= u[c - 1]
    cmpq    $0, %rdx
    jle     .L2_e
    movq    %r11, %rdi
    subq    $1, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
.L2_e:
    # if (k < nz - 1) s -= u[c + 1]
    cmpq    %r12, %rdx
    jge     .L2_f
    movq    %r11, %rdi
    addq    $1, %rdi
    leaq    (%rsi, %rdi, 8), %rdi
    movsd   (%rdi), %xmm1
    subsd   %xmm1, %xmm0
.L2_f:
    # v[c] = s
    leaq    (%r9, %r11, 8), %rdi
    movsd   %xmm0, (%rdi)
    
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .L2_in
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L2_mid
    incq    %rax
    cmpq    %r14, %rax
    jl      .L2_out
    
    # alpha = rr / dot(p, q)
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Ldpq:
    leaq    (%rsi, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    leaq    (%r9, %rax, 8), %rdx
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r11, %rax
    jl      .Ldpq
    movsd   24(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    
    # x[i] += alpha * p[i], r[i] -= alpha * q[i]
    xorq    %rax, %rax
.Lup:
    leaq    (%rsi, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    leaq    (%r9, %rax, 8), %rdx
    movsd   (%rdx), %xmm2
    leaq    (%r15, %rax, 8), %r11
    movsd   (%r11), %xmm3
    mulsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r11)
    leaq    (%r10, %rax, 8), %r11
    movsd   (%r11), %xmm3
    mulsd   %xmm1, %xmm2
    subsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11)
    incq    %rax
    cmpq    %r11, %rax
    jl      .Lup
    
    # rr_new = dot(r, r)
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Ldrn:
    leaq    (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r11, %rax
    jl      .Ldrn
    movsd   %xmm0, 32(%rsp)
    
    # beta = rr_new / rr
    movsd   24(%rsp), %xmm1
    movsd   32(%rsp), %xmm2
    divsd   %xmm1, %xmm2
    
    # p[i] = r[i] + beta * p[i]
    xorq    %rax, %rax
.Lup2:
    leaq    (%r10, %rax, 8), %rdi
    movsd   (%rdi), %xmm0
    leaq    (%rsi, %rax, 8), %rdx
    movsd   (%rdx), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm0, %xmm1
    leaq    (%rsi, %rax, 8), %rdi
    movsd   %xmm1, (%rdi)
    incq    %rax
    cmpq    %r11, %rax
    jl      .Lup2
    
    # rr = rr_new
    movsd   32(%rsp), 24(%rsp)
    
    decq    %rbx
    jne     .Lml
    
.Ldone:
    movsd   24(%rsp), %xmm0
    addq    $64, %rsp
    popq    %rbx
    popq    %rbp
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .section .rodata
    .align 8
.LC6:
    .quad   0x4018000000000000

    .section .note.GNU-stack,"",@progbits
    .size cg, .-cg
