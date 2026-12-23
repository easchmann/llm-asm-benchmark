.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    movq    %rsp, %rbp

    # Save all pointer args on stack
    # Original stack: rbp+56=A, rbp+64=B, rbp+72=F, rbp+80=C, rbp+88=D, rbp+96=G
    # But we also need to save sizes nl and nm
    movq    56(%rbp), %rax    # A
    pushq   %rax
    movq    64(%rbp), %rax    # B
    pushq   %rax
    movq    72(%rbp), %rax    # F
    pushq   %rax
    movq    80(%rbp), %rax    # C
    pushq   %rax
    movq    88(%rbp), %rax    # D
    pushq   %rax
    movq    96(%rbp), %rax    # G
    pushq   %rax
    # Also save nl and nm
    pushq   %rcx              # nl
    pushq   %r8               # nm

    # Now stack from rbp:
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
    # rbp+104: nl
    # rbp+112: nm

    # Sizes: rdi=ni, rsi=nj, rdx=nk, r9=E
    # Free registers: rax, rbx, r12, r13, r14, r15, r10, r11

    # ============================================================
    # MATMUL 1: E[i][j] = sum_k A[i*nk+k] * B[k*nj+j]
    # ============================================================
    movq    $0, %r10          # i
.m1_i:
    cmpq    %rdi, %r10
    jge     .m1_done

    movq    $0, %r11          # j
.m1_j:
    cmpq    %rsi, %r11
    jge     .m1_j_done

    xorpd   %xmm0, %xmm0
    movq    $0, %r12          # k

    # Precompute i*nk
    movq    %r10, %rax
    imulq   %rdx, %rax
    movq    %rax, -8(%rbp)    # save i*nk

    # k-loop
.m1_k:
    # A[i][k] at A + (i*nk+k)*8
    movq    %rax, %rbx        # rbx = i*nk
    addq    %r12, %rbx        # rbx = i*nk+k
    shlq    $3, %rbx          # rbx = (i*nk+k)*8
    movapd  (56(%rbp), %rbx), %xmm1  # A[i][k]

    # B[k][j] at B + (k*nj+j)*8
    movq    %r12, %rax
    imulq   %rsi, %rax        # rax = k*nj
    addq    %r11, %rax        # rax = k*nj+j
    shlq    $3, %rax          # rax = (k*nj+j)*8
    movapd  (64(%rbp), %rax), %xmm2  # B[k][j]

    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    addq    $1, %r12
    cmpq    %rdx, %r12
    jl      .m1_k

    # Store E[i][j] at E + (i*nj+j)*8
    movq    %r10, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    movpd   %xmm0, (%r9, %rax)

    addq    $1, %r11
    jmp     .m1_j

.m1_j_done:
    addq    $1, %r10
    jmp     .m1_i

.m1_done:
    # Load nl and nm for matmul 2
    movq    104(%rbp), %rcx   # nl
    movq    112(%rbp), %r8    # nm

    # ============================================================
    # MATMUL 2: F[i][j] = sum_k C[i*nm+k] * D[k*nl+j]
    # i: 0..nj-1, j: 0..nl-1, k: 0..nm-1
    # ============================================================
    movq    $0, %r10          # i
.m2_i:
    cmpq    %rsi, %r10
    jge     .m2_done

    movq    $0, %r11          # j
.m2_j:
    cmpq    %rcx, %r11
    jge     .m2_j_done

    xorpd   %xmm0, %xmm0
    movq    $0, %r12          # k

    # Precompute i*nm
    movq    %r10, %rax
    imulq   %r8, %rax

    # k-loop
.m2_k:
    # C[i][k] at C + (i*nm+k)*8
    movq    %rax, %rbx
    addq    %r12, %rbx
    shlq    $3, %rbx
    movapd  (80(%rbp), %rbx), %xmm1  # C[i][k]

    # D[k][j] at D + (k*nl+j)*8
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    movapd  (88(%rbp), %rax), %xmm2  # D[k][j]

    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    addq    $1, %r12
    cmpq    %r8, %r12
    jl      .m2_k

    # Store F[i][j] at F + (i*nl+j)*8
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    movpd   %xmm0, (72(%rbp), %rax)  # F[i][j]

    addq    $1, %r11
    jmp     .m2_j

.m2_j_done:
    addq    $1, %r10
    jmp     .m2_i

.m2_done:
    # ============================================================
    # MATMUL 3: G[i][j] = sum_k E[i*nj+k] * F[k*nl+j]
    # i: 0..ni-1, j: 0..nl-1, k: 0..nj-1
    # ============================================================
    movq    $0, %r10          # i
.m3_i:
    cmpq    %rdi, %r10
    jge     .m3_done

    movq    $0, %r11          # j
.m3_j:
    cmpq    %rcx, %r11
    jge     .m3_j_done

    xorpd   %xmm0, %xmm0
    movq    $0, %r12          # k

    # Precompute i*nj
    movq    %r10, %rax
    imulq   %rsi, %rax

    # k-loop
.m3_k:
    # E[i][k] at E + (i*nj+k)*8
    movq    %rax, %rbx
    addq    %r12, %rbx
    shlq    $3, %rbx
    movapd  (%r9, %rbx), %xmm1  # E[i][k]

    # F[k][j] at F + (k*nl+j)*8
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    movapd  (72(%rbp), %rax), %xmm2  # F[k][j]

    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0

    addq    $1, %r12
    cmpq    %rsi, %r12
    jl      .m3_k

    # Store G[i][j] at G + (i*nl+j)*8
    movq    %r10, %rax
    imulq   %rcx, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    movpd   %xmm0, (96(%rbp), %rax)  # G[i][j]

    addq    $1, %r11
    jmp     .m3_j

.m3_j_done:
    addq    $1, %r10
    jmp     .m3_i

.m3_done:
    # Pop saved values
    popq    %r8
    popq    %rcx
    popq    %rax   # G
    popq    %rax   # D
    popq    %rax   # C
    popq    %rax   # F
    popq    %rax   # B
    popq    %rax   # A
    popq    %rbp
    ret

.size mm3, .-mm3
