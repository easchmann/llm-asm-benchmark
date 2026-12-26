# mm2: tmp = alpha*A*B (tmp zeroed first), then D = D*beta + tmp*C.
# Loops are ordered i-k-j so the inner loop streams rows. Each output element
# gets the same sequence of IEEE operations as the reference C code, in the
# same order. The inner loops use SSE2 packed ops with a scalar tail.
#
# System V arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
# r8=tmp, r9=A, 7th=B, 8th=C, 9th=D (on the stack).

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $96, %rsp

    # Spill arguments to locals
    mov  %rdi, 0(%rsp)        # ni
    mov  %rsi, 8(%rsp)        # nj
    mov  %rdx, 16(%rsp)       # nk
    mov  %rcx, 24(%rsp)       # nl
    mov  %r8, 32(%rsp)        # tmp
    mov  %r9, 40(%rsp)        # A
    mov  16(%rbp), %rax
    mov  %rax, 48(%rsp)       # B
    mov  24(%rbp), %rax
    mov  %rax, 56(%rsp)       # C
    mov  32(%rbp), %rax
    mov  %rax, 64(%rsp)       # D
    movsd %xmm0, 72(%rsp)     # alpha
    movsd %xmm1, 80(%rsp)     # beta

    # ---------------- Stage 1: tmp = alpha * A * B ----------------
    xor  %r12, %r12           # i = 0
s1_i:
    cmp  0(%rsp), %r12
    jge  s1_done

    # rdi = tmp + i*nj (row i); zero it
    mov  %r12, %rax
    imul 8(%rsp), %rax
    mov  32(%rsp), %rdi
    lea  (%rdi,%rax,8), %rdi
    xorpd %xmm0, %xmm0
    mov  8(%rsp), %rcx
s1_z:
    cmp  $2, %rcx
    jl   s1_zt
    movupd %xmm0, (%rdi)
    add  $16, %rdi
    sub  $2, %rcx
    jmp  s1_z
s1_zt:
    test %rcx, %rcx
    jz   s1_zd
    movsd %xmm0, (%rdi)
s1_zd:

    xor  %r13, %r13           # k = 0
s1_k:
    cmp  16(%rsp), %r13
    jge  s1_kd

    # xmm0 = broadcast(alpha * A[i*nk + k])
    mov  %r12, %rax
    imul 16(%rsp), %rax
    add  %r13, %rax
    mov  40(%rsp), %rdx
    movsd (%rdx,%rax,8), %xmm0
    mulsd 72(%rsp), %xmm0
    unpcklpd %xmm0, %xmm0

    # rsi = B + k*nj (row k of B)
    mov  8(%rsp), %rax
    imul %r13, %rax
    mov  48(%rsp), %rsi
    lea  (%rsi,%rax,8), %rsi

    # rdi = tmp + i*nj (row i of tmp)
    mov  %r12, %rax
    imul 8(%rsp), %rax
    mov  32(%rsp), %rdi
    lea  (%rdi,%rax,8), %rdi

    mov  8(%rsp), %rcx        # j count = nj
s1_j:
    cmp  $2, %rcx
    jl   s1_jt
    movupd (%rsi), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rdi), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rdi)
    add  $16, %rsi
    add  $16, %rdi
    sub  $2, %rcx
    jmp  s1_j
s1_jt:
    test %rcx, %rcx
    jz   s1_jd
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)
s1_jd:
    add  $1, %r13
    jmp  s1_k
s1_kd:
    add  $1, %r12
    jmp  s1_i
s1_done:

    # ---------------- Stage 2: D = D*beta + tmp * C ----------------
    xor  %r12, %r12           # i = 0
s2_i:
    cmp  0(%rsp), %r12
    jge  s2_done

    # r14 = D + i*nl (row i of D)
    mov  %r12, %rax
    imul 24(%rsp), %rax
    mov  64(%rsp), %r14
    lea  (%r14,%rax,8), %r14

    # D row i *= beta
    movsd 80(%rsp), %xmm0
    unpcklpd %xmm0, %xmm0
    mov  %r14, %rdi
    mov  24(%rsp), %rcx
s2_s:
    cmp  $2, %rcx
    jl   s2_st
    movupd (%rdi), %xmm1
    mulpd %xmm0, %xmm1
    movupd %xmm1, (%rdi)
    add  $16, %rdi
    sub  $2, %rcx
    jmp  s2_s
s2_st:
    test %rcx, %rcx
    jz   s2_sd
    movsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)
s2_sd:

    xor  %r13, %r13           # k = 0
s2_k:
    cmp  8(%rsp), %r13        # k < nj
    jge  s2_kd

    # xmm0 = broadcast(tmp[i*nj + k])
    mov  %r12, %rax
    imul 8(%rsp), %rax
    add  %r13, %rax
    mov  32(%rsp), %rdx
    movsd (%rdx,%rax,8), %xmm0
    unpcklpd %xmm0, %xmm0

    # rsi = C + k*nl (row k of C)
    mov  %r13, %rax
    imul 24(%rsp), %rax
    mov  56(%rsp), %rsi
    lea  (%rsi,%rax,8), %rsi

    mov  %r14, %rdi           # D row i
    mov  24(%rsp), %rcx       # j count = nl
s2_j:
    cmp  $2, %rcx
    jl   s2_jt
    movupd (%rsi), %xmm1
    mulpd %xmm0, %xmm1
    movupd (%rdi), %xmm2
    addpd %xmm1, %xmm2
    movupd %xmm2, (%rdi)
    add  $16, %rsi
    add  $16, %rdi
    sub  $2, %rcx
    jmp  s2_j
s2_jt:
    test %rcx, %rcx
    jz   s2_jd
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)
s2_jd:
    add  $1, %r13
    jmp  s2_k
s2_kd:
    add  $1, %r12
    jmp  s2_i
s2_done:

    add  $96, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
