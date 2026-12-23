.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack: A, B, F, C, D, G
    # Stack layout (from rbp):
    # rbp+0:  saved rbp
    # rbp+8:  saved r15
    # rbp+16: saved r14
    # rbp+24: saved r13
    # rbp+32: saved r12
    # rbp+40: saved rbx
    # rbp+48: saved rax
    # rbp+56: A
    # rbp+64: B
    # rbp+72: F
    # rbp+80: C
    # rbp+88: D
    # rbp+96: G

    # Load sizes into registers we'll use throughout
    movq    %rdi, %r15     # r15 = ni
    movq    %rsi, %r14     # r14 = nj
    movq    %rdx, %r13     # r13 = nk
    movq    %rcx, %r12     # r12 = nl
    movq    %r8,  %r11     # r11 = nm

    # Load pointers
    movq    %r9,  %rbx     # rbx = E
    movq    56(%rbp), %r10  # r10 = A
    movq    64(%rbp), %r9   # r9  = B
    movq    72(%rbp), %rax  # rax = F
    movq    80(%rbp), %rcx  # rcx = C
    movq    88(%rbp), %r8   # r8  = D
    movq    96(%rbp), %rdi  # rdi = G

    # ============================================================
    # MATMUL 1: E[i][j] = sum_k A[i*nk+k] * B[k*nj+j]
    # i: 0..ni-1, j: 0..nj-1, k: 0..nk-1
    # Use: rsi=i, rdi=j, rdx=k
    # ============================================================
    xorq    %rsi, %rsi
.m1_i_loop:
    cmpq    %r15, %rsi
    jge     .m1_i_end

    xorq    %rdi, %rdi
.m1_j_loop:
    cmpq    %r14, %rdi
    jge     .m1_j_end

    xorpd   %xmm0, %xmm0

    # Precompute i*nk
    movq    %rsi, %rax
    imulq   %r13, %rax     # rax = i * nk

    xorq    %rdx, %rdx
.m1_k_loop:
    cmpq    %r13, %rdx
    jge     .m1_k_end

    # A[i][k] = A[(i*nk + k)]
    leaq    (%rax, %rdx), %rcx
    movq    %rcx, %r11
    # Compute byte offset
    imulq   $8, %rcx
    # A pointer is in r10
    addq    %rcx, %r10     # No! r10 is the A pointer, don't modify it

    # Better: compute address separately
    movq    %r10, %r11
    addq    %rcx, %r11     # r11 = A + (i*nk+k)*8
    movsd   (%r11), %xmm1

    # B[k][j] = B[(k*nj + j)]
    movq    %rdx, %rax
    imulq   %r14, %rax     # rax = k * nj
    addq    %rdi, %rax     # rax = k*nj + j
    imulq   $8, %rax
    movq    %r9, %r11
    addq    %rax, %r11     # r11 = B + (k*nj+j)*8
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .m1_k_loop

.m1_k_end:
    # Store E[i][j]
    movq    %rsi, %rax
    imulq   %r14, %rax     # rax = i * nj
    addq    %rdi, %rax     # rax = i*nj + j
    imulq   $8, %rax
    movq    %rbx, %r11
    addq    %rax, %r11     # r11 = E + (i*nj+j)*8
    movsd   %xmm0, (%r11)

    incq    %rdi
    jmp     .m1_j_loop

.m1_j_end:
    incq    %rsi
    jmp     .m1_i_loop

.m1_i_end:
    # ============================================================
    # MATMUL 2: F[i][j] = sum_k C[i*nm+k] * D[k*nl+j]
    # i: 0..nj-1, j: 0..nl-1, k: 0..nm-1
    # ============================================================
    xorq    %rsi, %rsi
.m2_i_loop:
    cmpq    %r14, %rsi
    jge     .m2_i_end

    xorq    %rdi, %rdi
.m2_j_loop:
    cmpq    %r12, %rdi
    jge     .m2_j_end

    xorpd   %xmm0, %xmm0

    # Precompute i*nm
    movq    %rsi, %rax
    imulq   %r11, %rax     # rax = i * nm

    xorq    %rdx, %rdx
.m2_k_loop:
    cmpq    %r11, %rdx
    jge     .m2_k_end

    # C[i][k] = C[(i*nm + k)]
    leaq    (%rax, %rdx), %rcx
    imulq   $8, %rcx
    movq    %rcx, %r10
    addq    %rcx, %r10     # r10 = C + (i*nm+k)*8
    movsd   (%r10), %xmm1

    # D[k][j] = D[(k*nl + j)]
    movq    %rdx, %rax
    imulq   %r12, %rax     # rax = k * nl
    addq    %rdi, %rax     # rax = k*nl + j
    imulq   $8, %rax
    movq    %rax, %r10
    addq    %rax, %r10     # r10 = D + (k*nl+j)*8
    movsd   (%r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .m2_k_loop

.m2_k_end:
    # Store F[i][j]
    movq    %rsi, %rax
    imulq   %r12, %rax     # rax = i * nl
    addq    %rdi, %rax     # rax = i*nl + j
    imulq   $8, %rax
    movq    %rax, %r10
    addq    %rax, %r10     # r10 = F + (i*nl+j)*8
    movsd   %xmm0, (%r10)

    incq    %rdi
    jmp     .m2_j_loop

.m2_j_end:
    incq    %rsi
    jmp     .m2_i_loop

.m2_i_end:
    # ============================================================
    # MATMUL 3: G[i][j] = sum_k E[i*nj+k] * F[k*nl+j]
    # i: 0..ni-1, j: 0..nl-1, k: 0..nj-1
    # ============================================================
    xorq    %rsi, %rsi
.m3_i_loop:
    cmpq    %r15, %rsi
    jge     .m3_i_end

    xorq    %rdi, %rdi
.m3_j_loop:
    cmpq    %r12, %rdi
    jge     .m3_j_end

    xorpd   %xmm0, %xmm0

    # Precompute i*nj
    movq    %rsi, %rax
    imulq   %r14, %rax     # rax = i * nj

    xorq    %rdx, %rdx
.m3_k_loop:
    cmpq    %r14, %rdx
    jge     .m3_k_end

    # E[i][k] = E[(i*nj + k)]
    leaq    (%rax, %rdx), %rcx
    imulq   $8, %rcx
    movq    %rcx, %r10
    addq    %rcx, %r10     # r10 = E + (i*nj+k)*8
    movsd   (%r10), %xmm1

    # F[k][j] = F[(k*nl + j)]
    movq    %rdx, %rax
    imulq   %r12, %rax     # rax = k * nl
    addq    %rdi, %rax     # rax = k*nl + j
    imulq   $8, %rax
    movq    %rax, %r10
    addq    %rax, %r10     # r10 = F + (k*nl+j)*8
    movsd   (%r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .m3_k_loop

.m3_k_end:
    # Store G[i][j]
    movq    %rsi, %rax
    imulq   %r12, %rax     # rax = i * nl
    addq    %rdi, %rax     # rax = i*nl + j
    imulq   $8, %rax
    movq    %rax, %r10
    addq    %rax, %r10     # r10 = G + (i*nl+j)*8
    movsd   %xmm0, (%r10)

    incq    %rdi
    jmp     .m3_j_loop

.m3_j_end:
    incq    %rsi
    jmp     .m3_i_loop

.m3_i_end:
    # Epilogue
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size mm3, .-mm3
