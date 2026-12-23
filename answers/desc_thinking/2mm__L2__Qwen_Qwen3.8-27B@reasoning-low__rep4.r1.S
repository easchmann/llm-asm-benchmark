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
    sub $16, %rsp

    # Parameters (System V ABI):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D

    mov %rdi, %r12            # ni
    mov %rsi, %r13            # nj
    mov %rdx, %r14            # nk
    mov %rcx, %r15            # nl
    mov %r8, %rbx             # tmp
    mov %r9, %r8              # A
    mov [rbp+16], %r9         # B
    mov [rbp+24], %r10        # C
    mov [rbp+32], %r11        # D

    movsd %xmm0, %xmm15       # alpha
    movsd %xmm1, %xmm14       # beta

    # ========== Phase 1: tmp = alpha * (A * B) ==========
    # A: ni x nk, B: nk x nj, tmp: ni x nj
    xor %esi, %esi
.i1_outer:
    cmp %r12, %rsi
    jge .i1_done

    # rdx = &A[i][0]
    mov %rsi, %rax
    imul %r14, %rax
    lea (%r8, %rax, 8), %rdx

    # Zero tmp[i][0..nj-1]
    mov %rsi, %rax
    imul %r13, %rax
    lea (%rbx, %rax, 8), %rcx
    xorps %xmm0, %xmm0
    mov %r13, %rax
    shr $1, %rax
    mov %rcx, %rdi
.z1:
    movupd %xmm0, (%rdi)
    add $16, %rdi
    dec %rax
    jnz .z1
    mov %r13, %rax
    test $1, %rax
    jz .z1d
    movq %xmm0, (%rdi)
.z1d:

    # k loop (r11 = k)
    xor %r11d, %r11d
.k1:
    cmp %r14, %r11
    jge .k1d

    # a = A[i][k], broadcast to both lanes
    movsd (%rdx, %r11, 8), %xmm0
    unpcklpd %xmm0, %xmm0

    # rax = &B[k][0] = B + k*nj*8
    mov %r11, %rcx
    imul %r13, %rcx
    lea (%r9, %rcx, 8), %rax

    # rcx = &tmp[i][0] = tmp + i*nj*8
    mov %rsi, %rdi
    imul %r13, %rdi
    lea (%rbx, %rdi, 8), %rcx

    # Vectorized j loop (2 doubles at a time)
    mov %r13, %rdi
    shr $1, %rdi
.j1v:
    movupd (%rax), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rcx), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rcx)
    add $16, %rax
    add $16, %rcx
    dec %rdi
    jnz .j1v
    # Odd remainder
    mov %r13, %rdi
    test $1, %rdi
    jz .j1d
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rcx), %xmm1
    movsd %xmm1, (%rcx)
.j1d:

    inc %r11
    jmp .k1
.k1d:

    # Restore r11 = D (was clobbered as k counter)
    mov [rbp+32], %r11

    # Scale tmp row by alpha
    mov %rsi, %rax
    imul %r13, %rax
    lea (%rbx, %rax, 8), %rcx
    mov %r13, %rax
    shr $1, %rax
    mov %rcx, %rdi
.s1v:
    movupd (%rdi), %xmm0
    mulpd %xmm15, %xmm0
    movupd %xmm0, (%rdi)
    add $16, %rdi
    dec %rax
    jnz .s1v
    mov %r13, %rax
    test $1, %rax
    jz .s1d
    movsd (%rdi), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rdi)
.s1d:

    inc %rsi
    jmp .i1_outer
.i1_done:

    # ========== Phase 2: D = (tmp * C) + beta * D ==========
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    xor %esi, %esi
.i2_outer:
    cmp %r12, %rsi
    jge .i2_done

    # rdx = &tmp[i][0]
    mov %rsi, %rax
    imul %r13, %rax
    lea (%rbx, %rax, 8), %rdx

    # rcx = &D[i][0]
    mov %rsi, %rax
    imul %r15, %rax
    lea (%r11, %rax, 8), %rcx

    # Scale D row by beta
    mov %r15, %rax
    shr $1, %rax
    mov %rcx, %rdi
.s2v:
    movupd (%rdi), %xmm0
    mulpd %xmm14, %xmm0
    movupd %xmm0, (%rdi)
    add $16, %rdi
    dec %rax
    jnz .s2v
    mov %r15, %rax
    test $1, %rax
    jz .s2d
    movsd (%rdi), %xmm0
    mulsd %xmm14, %xmm0
    movsd %xmm0, (%rdi)
.s2d:

    # j2 loop (rdi = j2)
    xor %edi, %edi
.j2_loop:
    cmp %r13, %rdi
    jge .j2_loop_end

    # t = tmp[i][j2], broadcast
    movsd (%rdx, %rdi, 8), %xmm0
    unpcklpd %xmm0, %xmm0

    # rax = &C[j2][0] = C + j2*nl*8
    mov %rdi, %rcx
    imul %r15, %rcx
    lea (%r10, %rcx, 8), %rax

    # rcx = &D[i][0] = D + i*nl*8
    mov %rsi, %r14
    imul %r15, %r14
    lea (%r11, %r14, 8), %rcx

    # Vectorized inner j loop (r14 = counter)
    mov %r15, %r14
    shr $1, %r14
.j2_vec:
    movupd (%rax), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rcx), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rcx)
    add $16, %rax
    add $16, %rcx
    dec %r14
    jnz .j2_vec
    # Odd remainder
    test $1, %r15
    jz .j2_next
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rcx), %xmm1
    movsd %xmm1, (%rcx)
.j2_next:

    inc %rdi
    jmp .j2_loop
.j2_loop_end:

    inc %rsi
    jmp .i2_outer
.i2_done:

    # Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm2, .-mm2
