.text
.globl mm3
# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# G = (A*B)*(C*D)   with A: ni x nk, B: nk x nj, C: nj x nm,
#                    D: nm x nl, E: ni x nj, F: nj x nl, G: ni x nl
# E and F are scratch.
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# Uses AVX2 and FMA.

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save sizes in callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # nm
    movq    %r9,  %rbp          # E

    # Stack argument offsets (after 6 pushes):
    #   56(%rsp) -> A, 64 -> B, 72 -> F, 80 -> C, 88 -> D, 96 -> G

    # ------------------------------------------------
    # Step 1: compute E = A * B
    #   E is ni x nj, A is ni x nk, B is nk x nj
    # ------------------------------------------------
    movq    56(%rsp), %r10      # A
    movq    64(%rsp), %r11      # B

    xorq    %rax, %rax          # i = 0
.L_AB_outer_i:
    cmpq    %r12, %rax
    jge     .L_AB_done

    # rdx = &A[i][0]
    movq    %rax, %rdx
    imulq   %r14, %rdx          # i * nk
    shlq    $3, %rdx
    addq    %r10, %rdx

    # rcx = &E[i][0]
    movq    %rax, %rcx
    imulq   %r13, %rcx          # i * nj
    shlq    $3, %rcx
    addq    %rbp, %rcx

    xorq    %rsi, %rsi          # j = 0

    # Vector loop if nj >= 4
    cmpq    $4, %r13
    jl      .L_AB_scalar_tail

    # r8 = nj - 3   (limit for j < nj-3)
    movq    %r13, %r8
    subq    $3, %r8

.L_AB_vector_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0
    xorq    %r9, %r9                # k = 0

.L_AB_vector_k:
    cmpq    %r14, %r9
    jge     .L_AB_vector_store

    # a = A[i][k], broadcast
    vbroadcastsd (%rdx,%r9,8), %ymm1
    # b = B[k][j..j+3]
    movq    %r9, %rdi
    imulq   %r13, %rdi              # k * nj
    shlq    $3, %rdi
    addq    %r11, %rdi
    leaq    (%rdi,%rsi,8), %rdi
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %r9
    jmp     .L_AB_vector_k

.L_AB_vector_store:
    leaq    (%rcx,%rsi,8), %rdi
    vmovupd %ymm0, (%rdi)
    addq    $4, %rsi
    cmpq    %r8, %rsi
    jl      .L_AB_vector_loop

.L_AB_scalar_tail:
    # Scalar tail for remaining columns
    cmpq    %r13, %rsi
    jge     .L_AB_next_i

.L_AB_scalar_j:
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0
    xorq    %r9, %r9                # k = 0

.L_AB_scalar_k:
    cmpq    %r14, %r9
    jge     .L_AB_scalar_store

    movsd   (%rdx,%r9,8), %xmm1     # A[i][k]
    # B[k][j]
    movq    %r9, %rdi
    imulq   %r13, %rdi
    shlq    $3, %rdi
    addq    %r11, %rdi
    leaq    (%rdi,%rsi,8), %rdi
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r9
    jmp     .L_AB_scalar_k

.L_AB_scalar_store:
    leaq    (%rcx,%rsi,8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rsi
    jmp     .L_AB_scalar_j

.L_AB_next_i:
    incq    %rax
    jmp     .L_AB_outer_i
.L_AB_done:

    # ------------------------------------------------
    # Step 2: compute F = C * D
    #   F is nj x nl, C is nj x nm, D is nm x nl
    # ------------------------------------------------
    movq    80(%rsp), %r10      # C
    movq    88(%rsp), %r11      # D
    movq    72(%rsp), %rdi      # F

    xorq    %rax, %rax          # i = 0 (over nj rows)
.L_CD_outer_i:
    cmpq    %r13, %rax
    jge     .L_CD_done

    # rdx = &C[i][0]
    movq    %rax, %rdx
    imulq   %rbx, %rdx          # i * nm
    shlq    $3, %rdx
    addq    %r10, %rdx

    # rcx = &F[i][0]
    movq    %rax, %rcx
    imulq   %r15, %rcx          # i * nl
    shlq    $3, %rcx
    addq    %rdi, %rcx

    xorq    %rsi, %rsi          # l = 0

    cmpq    $4, %r15
    jl      .L_CD_scalar_tail

    movq    %r15, %r8
    subq    $3, %r8

.L_CD_vector_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r9, %r9            # m = 0

.L_CD_vector_m:
    cmpq    %rbx, %r9
    jge     .L_CD_vector_store

    vbroadcastsd (%rdx,%r9,8), %ymm1    # C[i][m]
    # D[m][l..l+3]
    movq    %r9, %rdi
    imulq   %r15, %rdi           # m * nl
    shlq    $3, %rdi
    addq    %r11, %rdi
    leaq    (%rdi,%rsi,8), %rdi
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %r9
    jmp     .L_CD_vector_m

.L_CD_vector_store:
    leaq    (%rcx,%rsi,8), %rdi
    vmovupd %ymm0, (%rdi)
    addq    $4, %rsi
    cmpq    %r8, %rsi
    jl      .L_CD_vector_loop

.L_CD_scalar_tail:
    cmpq    %r15, %rsi
    jge     .L_CD_next_i

.L_CD_scalar_l:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9            # m = 0

.L_CD_scalar_m:
    cmpq    %rbx, %r9
    jge     .L_CD_scalar_store

    movsd   (%rdx,%r9,8), %xmm1
    # D[m][l]
    movq    %r9, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r11, %rdi
    leaq    (%rdi,%rsi,8), %rdi
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r9
    jmp     .L_CD_scalar_m

.L_CD_scalar_store:
    leaq    (%rcx,%rsi,8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rsi
    jmp     .L_CD_scalar_l

.L_CD_next_i:
    incq    %rax
    jmp     .L_CD_outer_i
.L_CD_done:

    # ------------------------------------------------
    # Step 3: compute G = E * F
    #   G is ni x nl, E is ni x nj, F is nj x nl
    # ------------------------------------------------
    movq    72(%rsp), %r10      # F
    movq    96(%rsp), %r11      # G

    xorq    %rax, %rax          # i = 0
.L_G_outer_i:
    cmpq    %r12, %rax
    jge     .L_G_done

    # rdx = &E[i][0]
    movq    %rax, %rdx
    imulq   %r13, %rdx          # i * nj
    shlq    $3, %rdx
    addq    %rbp, %rdx

    # rcx = &G[i][0]
    movq    %rax, %rcx
    imulq   %r15, %rcx          # i * nl
    shlq    $3, %rcx
    addq    %r11, %rcx

    xorq    %rsi, %rsi          # l = 0

    cmpq    $4, %r15
    jl      .L_G_scalar_tail

    movq    %r15, %r8
    subq    $3, %r8

.L_G_vector_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r9, %r9            # j = 0

.L_G_vector_j:
    cmpq    %r13, %r9
    jge     .L_G_vector_store

    # scalar e = E[i][j]
    movsd   (%rdx,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # F[j][l..l+3]
    movq    %r9, %rdi
    imulq   %r15, %rdi          # j * nl
    shlq    $3, %rdi
    addq    %r10, %rdi
    leaq    (%rdi,%rsi,8), %rdi
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %r9
    jmp     .L_G_vector_j

.L_G_vector_store:
    leaq    (%rcx,%rsi,8), %rdi
    vmovupd %ymm0, (%rdi)
    addq    $4, %rsi
    cmpq    %r8, %rsi
    jl      .L_G_vector_loop

.L_G_scalar_tail:
    cmpq    %r15, %rsi
    jge     .L_G_next_i

.L_G_scalar_l:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9            # j = 0

.L_G_scalar_j:
    cmpq    %r13, %r9
    jge     .L_G_scalar_store

    movsd   (%rdx,%r9,8), %xmm1
    # F[j][l]
    movq    %r9, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r10, %rdi
    leaq    (%rdi,%rsi,8), %rdi
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %r9
    jmp     .L_G_scalar_j

.L_G_scalar_store:
    leaq    (%rcx,%rsi,8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rsi
    jmp     .L_G_scalar_l

.L_G_next_i:
    incq    %rax
    jmp     .L_G_outer_i
.L_G_done:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
