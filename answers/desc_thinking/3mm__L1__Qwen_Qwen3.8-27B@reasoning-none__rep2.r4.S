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

    # Arguments (System V ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack (from original rsp before prologue): A, B, F, C, D, G
    # After pushq %rbp and mov %rsp, %rbp, and the 6 pushes:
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

    # Load sizes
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
    # MATMUL 1: E[i][j] = sum_k A[i][k] * B[k][j]
    # i: 0..ni-1, j: 0..nj-1, k: 0..nk-1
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

    # Precompute i*nk in rax for A row start
    movq    %rsi, %rax
    imulq   %r13, %rax     # rax = i * nk (element index)

    xorq    %rdx, %rdx
.m1_k_loop:
    cmpq    %r13, %rdx
    jge     .m1_k_end

    # A[i][k] at A[(i*nk + k)*8]
    movq    %rax, %rcx
    addq    %rdx, %rcx     # rcx = i*nk + k
    imulq   $8, %rcx
    movq    %r10, %r11
    addq    %rcx, %r11     # r11 = A + offset
    movsd   (%r11), %xmm1

    # B[k][j] at B[(k*nj + j)*8]
    movq    %rdx, %r11
    imulq   %r14, %r11     # r11 = k * nj
    addq    %rdi, %r11     # r11 = k*nj + j
    imulq   $8, %r11
    movq    %r9, %rcx
    addq    %r11, %rcx     # rcx = B + offset
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .m1_k_loop

.m1_k_end:
    # Store E[i][j] at E[(i*nj + j)*8]
    movq    %rsi, %rax
    imulq   %r14, %rax     # rax = i * nj
    addq    %rdi, %rax     # rax = i*nj + j
    imulq   $8, %rax
    movq    %rbx, %r11
    addq    %rax, %r11
    movsd   %xmm0, (%r11)

    incq    %rdi
    jmp     .m1_j_loop

.m1_j_end:
    incq    %rsi
    jmp     .m1_i_loop

.m1_i_end:
    # ============================================================
    # MATMUL 2: F[i][j] = sum_k C[i][k] * D[k][j]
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

    # Precompute i*nm in rax for C row start
    movq    %rsi, %rax
    imulq   %r11, %rax     # rax = i * nm (element index)

    xorq    %rdx, %rdx
.m2_k_loop:
    cmpq    %r11, %rdx
    jge     .m2_k_end

    # C[i][k] at C[(i*nm + k)*8]
    movq    %rax, %rcx
    addq    %rdx, %rcx     # rcx = i*nm + k
    imulq   $8, %rcx
    movq    %rcx, %r10
    addq    %rcx, %r10     # BUG: r10 should be base C, not offset
    # Fix: use rcx as offset, add to C base
    # Let me redo: C base is in %rcx? No, %rcx was overwritten. 
    # C base is in... I need to save it. Let me reload.
    movq    80(%rbp), %r10  # r10 = C
    addq    %rcx, %r10     # r10 = C + offset
    movsd   (%r10), %xmm1

    # D[k][j] at D[(k*nl + j)*8]
    movq    %rdx, %r11
    imulq   %r12, %r11     # r11 = k * nl
    addq    %rdi, %r11     # r11 = k*nl + j
    imulq   $8, %r11
    movq    %r8, %rcx
    addq    %r11, %rcx     # rcx = D + offset
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .m2_k_loop

.m2_k_end:
    # Store F[i][j] at F[(i*nl + j)*8]
    movq    %rsi, %rax
    imulq   %r12, %rax     # rax = i * nl
    addq    %rdi, %rax     # rax = i*nl + j
    imulq   $8, %rax
    movq    %rax, %r10
    addq    %rax, %r10     # BUG: r10 is F? No, F was in rax earlier, now rax is offset
    movq    72(%rbp), %r10  # r10 = F
    addq    %rax, %r10     # r10 = F + offset
    movsd   %xmm0, (%r10)

    incq    %rdi
    jmp     .m2_j_loop

.m2_j_end:
    incq    %rsi
    jmp     .m2_i_loop

.m2_i_end:
    # ============================================================
    # MATMUL 3: G[i][j] = sum_k E[i][k] * F[k][j]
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

    # Precompute i*nj in rax for E row start
    movq    %rsi, %rax
    imulq   %r14, %rax     # rax = i * nj (element index)

    xorq    %rdx, %rdx
.m3_k_loop:
    cmpq    %r14, %rdx
    jge     .m3_k_end

    # E[i][k] at E[(i*nj + k)*8]
    movq    %rax, %rcx
    addq    %rdx, %rcx     # rcx = i*nj + k
    imulq   $8, %rcx
    movq    %rbx, %r10     # r10 = E
    addq    %rcx, %r10
    movsd   (%r10), %xmm1

    # F[k][j] at F[(k*nl + j)*8]
    movq    %rdx, %r11
    imulq   %r12, %r11     # r11 = k * nl
    addq    %rdi, %r11     # r11 = k*nl + j
    imulq   $8, %r11
    movq    72(%rbp), %rcx  # rcx = F
    addq    %r11, %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .m3_k_loop

.m3_k_end:
    # Store G[i][j] at G[(i*nl + j)*8]
    movq    %rsi, %rax
    imulq   %r12, %rax     # rax = i * nl
    addq    %rdi, %rax     # rax = i*nl + j
    imulq   $8, %rax
    movq    %rdi, %r10     # r10 = G? No, G is in rdi? No, rdi = G was loaded earlier
    # Wait, rdi was set to G at the top. But we've been using rdi as column j.
    # I need to reload G pointer.
    movq    96(%rbp), %r10  # r10 = G
    addq    %rax, %r10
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
