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

        # Save size parameters in callee-saved registers
        movq    %rdi, %r12          # ni
        movq    %rsi, %r13          # nj
        movq    %rdx, %r14          # nk
        movq    %rcx, %r15          # nl
        movq    %r8,  %rbx          # nm
        movq    %r9,  %rbp          # E

        # ------------------------------------------------------------
        # Stage 1: E = A * B   (E: ni*nj, A: ni*nk, B: nk*nj)
        # ------------------------------------------------------------
        movq    8(%rsp), %rax       # A base
        movq    16(%rsp), %r8       # B base

        xorl    %edi, %edi          # i = 0
.L_i1:
        cmpq    %r12, %rdi
        jge     .L_end_i1

        # Compute E row pointer
        imulq   %r13, %rdi, %r9
        leaq    (%rbp, %r9, 8), %r11  # E_row

        # Compute A row pointer
        imulq   %r14, %rdi, %r9
        leaq    (%rax, %r9, 8), %r10  # A_row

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

        # A_ptr = A_row
        movq    %r10, %r9
        # B_ptr = B + j (row 0, column j) - as byte offset
        movq    %r8, %rcx
        leaq    (%rcx, %rsi, 8), %rcx

        xorl    %edx, %edx          # k = 0
.L_k1:
        cmpq    %r14, %rdx
        jge     .L_store_vec1

        # Load 4 B values from row k, columns j..j+3
        vmovupd (%rcx), %ymm5

        # Multiply and accumulate for each A value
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

        # Advance A_ptr by 4 doubles (32 bytes)
        addq    $32, %r9

        # Advance B_ptr to next row: B + (k+1)*nj*8 + j*8
        # (k+1)*nj*8 + j*8
        leaq    (%rdx, %r13), %rcx   # k+1 + nj? No, we need (k+1)*nj
        # Better: increment by nj*8 each time
        addq    %r13, %rcx           # this is wrong; need proper computation
        # We'll use a simpler approach: keep B_row and add nj*8 each iteration
        movq    %rcx, %rcx           # placeholder, but we'll replace below
        # Actually, let's just increment by nj*8 each iteration
        movq    %r8, %rcx
        imulq   %rdx, %r13, %r9      # k * nj
        addq    %r9, %rcx
        leaq    (%rcx, %rsi, 8), %rcx  # + j*8
        # But this does not add nj each iteration correctly.
        # Let's fix: we track B base and compute each time.
        # Simplest correct approach:
        # B_ptr = B + (k+1)*nj*8 + j*8
        movq    %rdx, %r9
        incq    %r9                  # k+1
        imulq   %r13, %r9            # (k+1)*nj
        leaq    (%r8, %r9, 8), %rcx  # B + (k+1)*nj*8
        leaq    (%rcx, %rsi, 8), %rcx # + j*8

        incq    %rdx
        jmp     .L_k1

.L_store_vec1:
        # Store 4 results to E[i*nj + j .. j+3]
        leaq    (%r11, %rsi, 8), %rcx
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)

        addq    $4, %rsi
        jmp     .L_j1

.L_scalar_j1:
        # Handle remaining 1-3 columns
        movq    %rsi, %rdx          # j index
        xorps   %xmm0, %xmm0        # sum = 0
        xorl    %eax, %eax          # k = 0

.L_k_scalar1:
        cmpq    %r14, %rax
        jge     .L_store_scalar1
        # Load A[i*nk + k] = A_row[k]
        movq    %r10, %rcx
        leaq    (%rcx, %rax, 8), %rcx
        movsd   (%rcx), %xmm1
        # Load B[k*nj + j]
        imulq   %r13, %rax, %rcx
        addq    %r8, %rcx
        addq    %rdx, %rcx
        movsd   (%rcx), %xmm2
        # Multiply and add
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %rax
        jmp     .L_k_scalar1

.L_store_scalar1:
        # Store result
        leaq    (%r11, %rdx, 8), %rcx
        movsd   %xmm0, (%rcx)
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

        # Compute C row pointer
        imulq   %rbx, %rdi, %r10
        leaq    (%rax, %r10, 8), %r10  # C_row

        # Compute F row pointer
        imulq   %r15, %rdi, %r11
        leaq    (%r9, %r11, 8), %r11   # F_row

        xorl    %esi, %esi          # j = 0
.L_j2:
        cmpq    %r15, %rsi
        jge     .L_next_i2

        # Check for 4 columns
        movq    %r15, %r9
        subq    %rsi, %r9
        cmpq    $4, %r9
        jl      .L_scalar_j2

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # C_ptr = C_row
        movq    %r10, %r9
        # D_ptr = D + j (byte offset)
        movq    %r8, %rcx
        leaq    (%rcx, %rsi, 8), %rcx

        xorl    %edx, %edx          # k = 0
.L_k2:
        cmpq    %rbx, %rdx
        jge     .L_store_vec2

        # Load 4 D values from row k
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

        # D_ptr = D + (k+1)*nl*8 + j*8
        movq    %rdx, %r9
        incq    %r9
        imulq   %r15, %r9
        leaq    (%r8, %r9, 8), %rcx
        leaq    (%rcx, %rsi, 8), %rcx

        incq    %rdx
        jmp     .L_k2

.L_store_vec2:
        leaq    (%r11, %rsi, 8), %rcx
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)

        addq    $4, %rsi
        jmp     .L_j2

.L_scalar_j2:
        # Handle remaining 1-3 columns
        movq    %rsi, %rdx
        xorps   %xmm0, %xmm0
        xorl    %eax, %eax

.L_k_scalar2:
        cmpq    %rbx, %rax
        jge     .L_store_scalar2
        # Load C[i*nm + k] = C_row[k]
        movq    %r10, %rcx
        leaq    (%rcx, %rax, 8), %rcx
        movsd   (%rcx), %xmm1
        # Load D[k*nl + j]
        imulq   %r15, %rax, %rcx
        addq    %r8, %rcx
        addq    %rdx, %rcx
        movsd   (%rcx), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %rax
        jmp     .L_k_scalar2

.L_store_scalar2:
        leaq    (%r11, %rdx, 8), %rcx
        movsd   %xmm0, (%rcx)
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

        # Compute E row pointer
        imulq   %r13, %rdi, %r9
        leaq    (%rbp, %r9, 8), %r10  # E_row

        # Compute G row pointer
        imulq   %r15, %rdi, %r9
        leaq    (%rax, %r9, 8), %r11  # G_row

        xorl    %esi, %esi          # j = 0
.L_j3:
        cmpq    %r15, %rsi
        jge     .L_next_i3

        # Check for 4 columns
        movq    %r15, %r9
        subq    %rsi, %r9
        cmpq    $4, %r9
        jl      .L_scalar_j3

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # E_ptr = E_row
        movq    %r10, %r9
        # F_ptr = F + j (byte offset)
        movq    %r8, %rcx
        leaq    (%rcx, %rsi, 8), %rcx

        xorl    %edx, %edx          # k = 0
.L_k3:
        cmpq    %r13, %rdx
        jge     .L_store_vec3

        # Load 4 F values from row k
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

        # F_ptr = F + (k+1)*nl*8 + j*8
        movq    %rdx, %r9
        incq    %r9
        imulq   %r15, %r9
        leaq    (%r8, %r9, 8), %rcx
        leaq    (%rcx, %rsi, 8), %rcx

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
        # Handle remaining 1-3 columns
        movq    %rsi, %rdx
        xorps   %xmm0, %xmm0
        xorl    %eax, %eax

.L_k_scalar3:
        cmpq    %r13, %rax
        jge     .L_store_scalar3
        # Load E[i*nj + k] = E_row[k]
        movq    %r10, %rcx
        leaq    (%rcx, %rax, 8), %rcx
        movsd   (%rcx), %xmm1
        # Load F[k*nl + j]
        imulq   %r15, %rax, %rcx
        addq    %r8, %rcx
        addq    %rdx, %rcx
        movsd   (%rcx), %xmm2
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        addq    $1, %rax
        jmp     .L_k_scalar3

.L_store_scalar3:
        leaq    (%r11, %rdx, 8), %rcx
        movsd   %xmm0, (%rcx)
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

        .section .note.GNU-stack,"",@progbits
