    .globl mm2
    .type mm2, @function
    .text

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp

    # Save parameters
    # r12=ni, r13=nj, r14=nk, r15=nl, rbx=tmp, r8=A
    # [rbp-48]=B, [rbp-56]=C, [rbp-64]=D, [rbp-72]=alpha, [rbp-80]=beta
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %r8
    mov [rbp+16], [rbp-48]
    mov [rbp+24], [rbp-56]
    mov [rbp+32], [rbp-64]
    movsd %xmm0, [rbp-72]
    movsd %xmm1, [rbp-80]

    # ========== Phase 1: tmp = alpha * (A * B) ==========
    # For each row i: zero tmp row, accumulate A[i][k]*B row k, then scale by alpha
    movsd [rbp-72], %xmm5       # xmm5 = alpha

    xor %esi, %esi              # i = 0
.i1_outer:
    cmp %r12, %rsi
    jge .i1_done

    # r10 = &A[i][0] = A + i*nk*8
    mov %rsi, %rax
    imul %r14, %rax
    lea (%r8, %rax, 8), %r10

    # r9 = &tmp[i][0] = tmp + i*nj*8
    mov %rsi, %rax
    imul %r13, %rax
    lea (%rbx, %rax, 8), %r9

    # Zero tmp[i][0..nj-1]
    xorps %xmm0, %xmm0
    mov %r13, %rcx
    mov %r9, %rdx
    shr $1, %rcx
.z1:
    movups %xmm0, (%rdx)
    add $16, %rdx
    dec %rcx
    jnz .z1
    mov %r13, %rcx
    test $1, %rcx
    jz .z1d
    movq %xmm0, (%rdx)
.z1d:

    # k loop: accumulate outer product
    xor %ecx, %ecx
.k1:
    cmp %r14, %rcx
    jge .k1d

    # Broadcast a = A[i][k] into both lanes
    movsd (%r10, %rcx, 8), %xmm0
    unpcklpd %xmm0, %xmm0

    # r11 = &B[k][0] = B + k*nj*8
    mov [rbp-48], %rax
    mov %rcx, %rdx
    imul %r13, %rdx
    lea (%rax, %rdx, 8), %r11

    # Vectorized j loop: tmp[i][j] += a * B[k][j]
    mov %r13, %rax
    mov %r9, %rdx
    shr $1, %rax
.j1v:
    movupd (%r11), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rdx), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rdx)
    add $16, %rdx
    add $16, %r11
    dec %rax
    jnz .j1v
    mov %r13, %rax
    test $1, %rax
    jz .j1vd
    movsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)
.j1vd:

    inc %rcx
    jmp .k1
.k1d:

    # Scale tmp row by alpha
    mov %r13, %rax
    mov %r9, %rdx
    shr $1, %rax
.a1v:
    movupd (%rdx), %xmm0
    mulpd %xmm5, %xmm0
    movupd %xmm0, (%rdx)
    add $16, %rdx
    dec %rax
    jnz .a1v
    mov %r13, %rax
    test $1, %rax
    jz .a1vd
    movsd (%rdx), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdx)
.a1vd:

    inc %rsi
    jmp .i1_outer
.i1_done:

    # ========== Phase 2: D = (tmp * C) + beta * D ==========
    # For each row i: scale D row by beta, then accumulate tmp[i][j2]*C row j2
    movsd [rbp-80], %xmm5       # xmm5 = beta

    xor %esi, %esi              # i = 0
.i2_outer:
    cmp %r12, %rsi
    jge .i2_done

    # r10 = &tmp[i][0] = tmp + i*nj*8
    mov %rsi, %rax
    imul %r13, %rax
    lea (%rbx, %rax, 8), %r10

    # r9 = &D[i][0] = D + i*nl*8
    mov [rbp-64], %rax
    mov %rsi, %rdx
    imul %r15, %rdx
    lea (%rax, %rdx, 8), %r9

    # Scale D row by beta
    mov %r15, %rax
    mov %r9, %rdx
    shr $1, %rax
.s2v:
    movupd (%rdx), %xmm0
    mulpd %xmm5, %xmm0
    movupd %xmm0, (%rdx)
    add $16, %rdx
    dec %rax
    jnz .s2v
    mov %r15, %rax
    test $1, %rax
    jz .s2vd
    movsd (%rdx), %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, (%rdx)
.s2vd:

    # j2 loop: accumulate outer product
    xor %ecx, %ecx
.j2:
    cmp %r13, %rcx
    jge .j2d

    # Broadcast t = tmp[i][j2]
    movsd (%r10, %rcx, 8), %xmm0
    unpcklpd %xmm0, %xmm0

    # r11 = &C[j2][0] = C + j2*nl*8
    mov [rbp-56], %rax
    mov %rcx, %rdx
    imul %r15, %rdx
    lea (%rax, %rdx, 8), %r11

    # Vectorized j loop: D[i][j] += t * C[j2][j]
    mov %r15, %rax
    mov %r9, %rdx
    shr $1, %rax
.j2v:
    movupd (%r11), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rdx), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rdx)
    add $16, %rdx
    add $16, %r11
    dec %rax
    jnz .j2v
    mov %r15, %rax
    test $1, %rax
    jz .j2vd
    movsd (%r11), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdx), %xmm1
    movsd %xmm1, (%rdx)
.j2vd:

    inc %rcx
    jmp .j2
.j2d:

    inc %rsi
    jmp .i2_outer
.i2_done:

    # Epilogue
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm2, .-mm2
