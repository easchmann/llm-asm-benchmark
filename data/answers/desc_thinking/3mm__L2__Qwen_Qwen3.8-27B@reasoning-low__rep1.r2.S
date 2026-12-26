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
    pushq   %r11

    # Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args:    rbp+16=A, rbp+24=B, rbp+32=F, rbp+40=C, rbp+48=D, rbp+56=G

    # Save into callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8,  %r11      # nm
    movq    %r9,  %rbx      # E

    # --- Matmul 1: E = A * B ---
    # m=ni, n=nj, k=nk
    movq    %r12,        %rdi     # m = ni
    movq    %r13,        %rsi     # n = nj
    movq    %r14,        %rdx     # k = nk
    movq    16(%rbp),    %rcx     # A
    movq    24(%rbp),    %r8      # B
    movq    %rbx,        %r9      # E (output)
    call    matmul

    # --- Matmul 2: F = C * D ---
    # m=nj, n=nl, k=nm
    movq    %r13,        %rdi     # m = nj
    movq    %r15,        %rsi     # n = nl
    movq    %r11,        %rdx     # k = nm
    movq    40(%rbp),    %rcx     # C
    movq    48(%rbp),    %r8      # D
    movq    32(%rbp),    %r9      # F (output)
    call    matmul

    # --- Matmul 3: G = E * F ---
    # m=ni, n=nl, k=nj
    movq    %r12,        %rdi     # m = ni
    movq    %r15,        %rsi     # n = nl
    movq    %r13,        %rdx     # k = nj
    movq    %rbx,        %rcx     # E
    movq    32(%rbp),    %r8      # F
    movq    56(%rbp),    %r9      # G (output)
    call    matmul

    # Epilogue
    popq    %r11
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

    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # k
    movq    %rcx, %r15      # A base
    movq    %r8,  %rbx      # B base
    movq    %r9,  %r11      # C base

    # i loop: i = 0 .. m-1
    xorl    %edi, %edi
.Li_loop:
    # ptr_A_row = A + i*k*8
    movq    %r14, %rax
    imulq   %rdi, %rax
    leaq    (%r15, %rax, 8), %rcx

    # ptr_C_row = C + i*n*8
    movq    %r13, %rax
    imulq   %rdi, %rax
    leaq    (%r11, %rax, 8), %rdx

    # j loop: j = 0 .. n-1
    xorl    %esi, %esi
.Lj_loop:
    # ptr_B_start = B + j*8  (i.e. B[0][j])
    leaq    (%rbx, %rsi, 8), %r10

    # Inner dot-product loop over p = 0 .. k-1
    xorps   %xmm0, %xmm0            # sum = 0.0
    movq    %rcx, %r8               # A row pointer
    movq    %r10, %r9               # B column pointer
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
