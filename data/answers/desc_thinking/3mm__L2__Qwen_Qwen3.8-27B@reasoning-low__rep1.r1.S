    .globl mm3
    .text

    # void mm3(long ni, long nj, long nk, long nl, long nm,
    #           double *E, const double *A, const double *B,
    #           double *F, const double *C, const double *D, double *G)
    #
    # Computes G = (A*B) * (C*D)
    #   A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
    #   E: ni x nj (scratch = A*B), F: nj x nl (scratch = C*D), G: ni x nl (output)

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    # Save all 12 parameters to locals
    # Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args: [rbp+16]=A, [rbp+24]=B, [rbp+32]=F, [rbp+40]=C, [rbp+48]=D, [rbp+56]=G
    movq    %rdi,   -8(%rbp)        # ni
    movq    %rsi,   -16(%rbp)       # nj
    movq    %rdx,   -24(%rbp)       # nk
    movq    %rcx,   -32(%rbp)       # nl
    movq    %r8,    -40(%rbp)       # nm
    movq    %r9,    -48(%rbp)       # E
    movq    16(%rbp), -56(%rbp)     # A
    movq    24(%rbp), -64(%rbp)     # B
    movq    32(%rbp), -72(%rbp)     # F
    movq    40(%rbp), -80(%rbp)     # C
    movq    48(%rbp), -88(%rbp)     # D
    movq    56(%rbp), -96(%rbp)     # G

    # --- Matmul 1: E = A * B ---
    # m=ni, n=nj, k=nk; A ptr, B ptr, E ptr
    movq    -8(%rbp),  %rdi         # m = ni
    movq    -16(%rbp), %rsi         # n = nj
    movq    -24(%rbp), %rdx         # k = nk
    movq    -56(%rbp), %rcx         # A
    movq    -64(%rbp), %r8          # B
    movq    -48(%rbp), %r9          # E (output)
    call    matmul

    # --- Matmul 2: F = C * D ---
    # m=nj, n=nl, k=nm; C ptr, D ptr, F ptr
    movq    -16(%rbp), %rdi         # m = nj
    movq    -32(%rbp), %rsi         # n = nl
    movq    -40(%rbp), %rdx         # k = nm
    movq    -80(%rbp), %rcx         # C
    movq    -88(%rbp), %r8          # D
    movq    -72(%rbp), %r9          # F (output)
    call    matmul

    # --- Matmul 3: G = E * F ---
    # m=ni, n=nl, k=nj; E ptr, F ptr, G ptr
    movq    -8(%rbp),  %rdi         # m = ni
    movq    -32(%rbp), %rsi         # n = nl
    movq    -16(%rbp), %rdx         # k = nj
    movq    -48(%rbp), %rcx         # E
    movq    -72(%rbp), %r8          # F
    movq    -96(%rbp), %r9          # G (output)
    call    matmul

    # Epilogue
    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # -----------------------------------------------------------------------
    # matmul: C = A * B
    #   %rdi = m (rows of A)
    #   %rsi = n (cols of B)
    #   %rdx = k (inner dim)
    #   %rcx = A (m x k, row-major)
    #   %r8  = B (k x n, row-major)
    #   %r9  = C (m x n, row-major, output)
    # -----------------------------------------------------------------------
matmul:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Load params into callee-saved registers
    movq    %rdi, %r12              # m
    movq    %rsi, %r13              # n
    movq    %rdx, %r14              # k
    movq    %rcx, %r15              # A base
    movq    %r8,  %rbx              # B base
    movq    %r9,  %r11              # C base

    # i loop: i = 0 to m-1
    xorl    %edi, %edi
.Li_loop:
    # ptr_A = A + i*k*8
    movq    %r14, %rax
    imulq   %rdi, %rax
    leaq    (%r15, %rax, 8), %rcx

    # ptr_C_row = C + i*n*8
    movq    %r13, %rax
    imulq   %rdi, %rax
    leaq    (%r11, %rax, 8), %rdx

    # j loop: j = 0 to n-1
    xorl    %esi, %esi
.Lj_loop:
    # ptr_B_col = B + j*8 (start of column j)
    leaq    (%rbx, %rsi, 8), %r10

    # Inner dot-product loop over p = 0 to k-1
    xorps   %xmm0, %xmm0            # sum = 0.0
    movq    %rcx, %r8               # r8 = ptr into A row
    movq    %r10, %r9               # r9 = ptr into B column
    movq    %r14, %rax              # p counter

.Linner:
    movsd   (%r9), %xmm1            # xmm1 = B[p][j]
    mulsd   (%r8), %xmm1            # xmm1 = B[p][j] * A[i][p]
    addsd   %xmm1, %xmm0            # sum += A[i][p] * B[p][j]
    addq    $8, %r8                 # A ptr += 8
    leaq    (%r9, %r13, 8), %r9    # B ptr += n*8
    decq    %rax
    jnz     .Linner

    # Store C[i][j] = sum
    leaq    (%rdx, %rsi, 8), %r8
    movsd   %xmm0, (%r8)

    # Next j
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .Lj_loop

    # Next i
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Li_loop

    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
