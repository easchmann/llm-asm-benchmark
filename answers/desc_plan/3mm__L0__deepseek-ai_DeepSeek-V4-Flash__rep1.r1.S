        .text
        .globl  mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C, 40(%rsp)=D, 48(%rsp)=G

mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Argument and size registers
        movq    %rdi, %r12          # ni
        movq    %rsi, %r13          # nj
        movq    %rdx, %r14          # nk
        movq    %rcx, %r15          # nl
        movq    %r8,  %rbx          # nm
        movq    %r9,  %rbp          # E (callee-saved)

        # ------------------------------------------------------------
        # Stage 1: E = A * B   (E: ni*nj, A: ni*nk, B: nk*nj)
        # ------------------------------------------------------------
        movq    8(%rsp), %rax       # A
        movq    16(%rsp), %r8       # B

        xorl    %edi, %edi          # i = 0
.L_i1:
        cmpq    %r12, %rdi
        jge     .L_end_i1

        # Compute row pointers
        imulq   %r14, %rdi, %r9
        leaq    (%rax, %r9, 8), %r10  # A_row
        imulq   %r13, %rdi, %r9
        leaq    (%rbp, %r9, 8), %r11  # E_row

        xorl    %esi, %esi          # j = 0
.L_j1:
        cmpq    %r13, %rsi
        jge     .L_next_i1

        # Check if 4 columns remain
        movq    %r13, %r9
        subq    %rsi, %r9
        cmpq    $4, %r9
        jl      .L_scalar_j1

        # Vector block: 4 columns
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # A_ptr starts at A_row
        movq    %r10, %r9           # A_ptr
        # B_ptr starts at B + j (row 0, column j)
        movq    %r8, %rcx
        addq    %rsi, %rcx
        shlq    $3, %rcx            # *8

        xorl    %edx, %edx          # k = 0
.L_k1:
        cmpq    %r14, %rdx
        jge     .L_store_vec1

        # Load 4 A values (row i, column k..k+3)
        vmovupd (%r9), %ymm4
        # Load 4 B values (row k, column j..j+3)
        vmovupd (%rcx), %ymm5

        # Accumulate for each j-column
        vbroadcastsd (%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0

        vbroadcastsd 8(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vbroadcastsd 16(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        vbroadcastsd 24(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        # Advance A_ptr by 4 doubles
        addq    $32, %r9
        # Advance B_ptr to next row: B_ptr = B_base + (k+1)*nj + j
        # Use imul and lea for clarity
        leaq    (%rdx, %r13), %rcx   # (k+1)*nj
        addq    %rsi, %rcx
        shlq    $3, %rcx
        addq    %r8, %rcx           # + B_base

        incq    %rdx
        jmp     .L_k1

.L_store_vec1:
        # E[i*nj + j .. j+3]
        leaq    (%r11, %rsi, 8), %rcx
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)

        addq    $4, %rsi
        jmp     .L_j1

.L_scalar_j1:
        # scalar remainder (1-3)
        movq    %rsi, %rdx          # loop j
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r10, %r9           # A_ptr
        xorl    %eax, %eax          # k = 0
.L_k_scalar1:
        cmpq    %r14, %rax
        jge     .L_store_scalar1
        vmovsd  (%r9), %xmm1
        # B offset: k*nj + j
        imulq   %r13, %rax, %rcx
        leaq    (%r8, %rcx, 8), %rcx
        vmovsd  (%rcx, %rdx, 8), %xmm2
        vfmadd231sd %xmm1, %xmm2, %xmm0
        addq    $8, %r9
        incq    %rax
        jmp     .L_k_scalar1
.L_store_scalar1:
        leaq    (%r11, %rdx, 8), %rcx
        vmovsd  %xmm0, (%rcx)
        incq    %rsi
        jmp     .L_j1

.L_next_i1:
        incq    %rdi
        jmp     .L_i1
.L_end_i1:

        # ------------------------------------------------------------
        # Stage 2: F = C * D   (F: nj*nl, C: nj*nm, D: nm*nl)
        # ------------------------------------------------------------
        movq    32(%rsp), %rax      # C
        movq    40(%rsp), %r8       # D
        movq    24(%rsp), %r9       # F

        xorl    %edi, %edi          # i = 0
.L_i2:
        cmpq    %r13, %rdi
        jge     .L_end_i2

        # Row pointers
        imulq   %rbx, %rdi, %r10
        leaq    (%rax, %r10, 8), %r10  # C_row
        imulq   %r15, %rdi, %r11
        leaq    (%r9, %r11, 8), %r11   # F_row

        xorl    %esi, %esi          # j = 0
.L_j2:
        cmpq    %r15, %rsi
        jge     .L_next_i2

        # Check for 4 columns
        movq    %r15, %r11
        subq    %rsi, %r11
        cmpq    $4, %r11
        jl      .L_scalar_j2

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r10, %r9           # C_ptr
        movq    %r8, %rcx           # D_ptr = D + j
        addq    %rsi, %rcx
        shlq    $3, %rcx

        xorl    %edx, %edx          # k = 0
.L_k2:
        cmpq    %rbx, %rdx
        jge     .L_store_vec2

        vmovupd (%r9), %ymm4
        vmovupd (%rcx), %ymm5

        vbroadcastsd (%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0

        vbroadcastsd 8(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vbroadcastsd 16(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        vbroadcastsd 24(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $32, %r9
        leaq    (%rdx, %r15), %rcx   # (k+1)*nl
        addq    %rsi, %rcx
        shlq    $3, %rcx
        addq    %r8, %rcx

        incq    %rdx
        jmp     .L_k2

.L_store_vec2:
        # F[i*nl + j .. j+3]
        leaq    (%r11, %rsi, 8), %rcx
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)

        addq    $4, %rsi
        jmp     .L_j2

.L_scalar_j2:
        movq    %rsi, %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r10, %r9
        xorl    %eax, %eax
.L_k_scalar2:
        cmpq    %rbx, %rax
        jge     .L_store_scalar2
        vmovsd  (%r9), %xmm1
        imulq   %r15, %rax, %rcx
        leaq    (%r8, %rcx, 8), %rcx
        vmovsd  (%rcx, %rdx, 8), %xmm2
        vfmadd231sd %xmm1, %xmm2, %xmm0
        addq    $8, %r9
        incq    %rax
        jmp     .L_k_scalar2
.L_store_scalar2:
        leaq    (%r11, %rdx, 8), %rcx
        vmovsd  %xmm0, (%rcx)
        incq    %rsi
        jmp     .L_j2

.L_next_i2:
        incq    %rdi
        jmp     .L_i2
.L_end_i2:

        # ------------------------------------------------------------
        # Stage 3: G = E * F   (G: ni*nl, E: ni*nj, F: nj*nl)
        # ------------------------------------------------------------
        movq    48(%rsp), %rax      # G
        movq    24(%rsp), %r8       # F

        xorl    %edi, %edi          # i = 0
.L_i3:
        cmpq    %r12, %rdi
        jge     .L_end_i3

        # E_row
        imulq   %r13, %rdi, %r9
        leaq    (%rbp, %r9, 8), %r10  # E_row
        # G_row
        imulq   %r15, %rdi, %r9
        leaq    (%rax, %r9, 8), %r11  # G_row

        xorl    %esi, %esi          # j = 0
.L_j3:
        cmpq    %r15, %rsi
        jge     .L_next_i3

        # Check 4 columns
        movq    %r15, %r9
        subq    %rsi, %r9
        cmpq    $4, %r9
        jl      .L_scalar_j3

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r10, %r9           # E_ptr
        movq    %r8, %rcx           # F_ptr = F + j
        addq    %rsi, %rcx
        shlq    $3, %rcx

        xorl    %edx, %edx          # k = 0
.L_k3:
        cmpq    %r13, %rdx
        jge     .L_store_vec3

        vmovupd (%r9), %ymm4        # E[i][k..k+3]
        vmovupd (%rcx), %ymm5        # F[k][j..j+3]

        vbroadcastsd (%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0

        vbroadcastsd 8(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vbroadcastsd 16(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        vbroadcastsd 24(%r9), %ymm6
        vmulpd  %ymm6, %ymm5, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $32, %r9
        leaq    (%rdx, %r15), %rcx   # (k+1)*nl
        addq    %rsi, %rcx
        shlq    $3, %rcx
        addq    %r8, %rcx

        incq    %rdx
        jmp     .L_k3

.L_store_vec3:
        leaq    (%r11, %rsi, 8), %rcx
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)

        addq    $4, %rsi
        jmp     .L_j3

.L_scalar_j3:
        movq    %rsi, %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r10, %r9
        xorl    %eax, %eax
.L_k_scalar3:
        cmpq    %r13, %rax
        jge     .L_store_scalar3
        vmovsd  (%r9), %xmm1
        imulq   %r15, %rax, %rcx
        leaq    (%r8, %rcx, 8), %rcx
        vmovsd  (%rcx, %rdx, 8), %xmm2
        vfmadd231sd %xmm1, %xmm2, %xmm0
        addq    $8, %r9
        incq    %rax
        jmp     .L_k_scalar3
.L_store_scalar3:
        leaq    (%r11, %rdx, 8), %rcx
        vmovsd  %xmm0, (%rcx)
        incq    %rsi
        jmp     .L_j3

.L_next_i3:
        incq    %rdi
        jmp     .L_i3
.L_end_i3:

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
