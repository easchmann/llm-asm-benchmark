.section .text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes G = (A * B) * (C * D) using E and F as scratch space.
# All matrices are row-major. Uses AVX2 for inner loops.

mm3:
    # --- Prologue: save callee-saved registers ---
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # --- Save register arguments into callee-saved registers ---
    mov     %rdi, %rbx        # ni
    mov     %rsi, %rbp        # nj
    mov     %rdx, %r12        # nk
    mov     %rcx, %r13        # nl
    mov     %r8,  %r14        # nm
    mov     %r9,  %r15        # E

    # --- Load stack arguments (after 6 pushes, rsp = original_rsp - 48) ---
    # Original stack offsets: A=8, B=16, F=24, C=32, D=40, G=48
    mov     56(%rsp), %rdi    # A
    mov     64(%rsp), %rsi    # B
    mov     72(%rsp), %rdx    # F
    mov     80(%rsp), %rcx    # C
    mov     88(%rsp), %r8     # D
    mov     96(%rsp), %r9     # G

    # --- Allocate stack space for temporaries (80 bytes = 10 slots) ---
    sub     $80, %rsp

    # ============================================================
    # First matmul: E = A * B   (M=ni, N=nj, K=nk)
    # ============================================================

    # Zero E (ni x nj)
    mov     %rbx, %rax
    imul    %rbp, %rax                # total = ni * nj
    test    %rax, %rax
    jz      matmul1_after_zero
    mov     %r15, %r10                # ptr = E
    vxorpd  %xmm0, %xmm0, %xmm0
zero_E_loop:
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %rax
    jnz     zero_E_loop

matmul1_after_zero:

    # Precompute strides (in bytes)
    mov     %r12, %rax                # K = nk
    shl     $3, %rax
    mov     %rax, 24(%rsp)            # A_stride = K*8
    mov     %rbp, %rax                # N = nj
    shl     $3, %rax
    mov     %rax, 32(%rsp)            # B_stride = N*8
    mov     %rax, 40(%rsp)            # C_stride = N*8

    # k = 0
    mov     $0, 0(%rsp)

k_loop1:
    mov     0(%rsp), %rax
    cmp     %r12, %rax
    jge     k_loop1_done

    # B_row = B + k * B_stride
    mov     0(%rsp), %rax
    imul    32(%rsp), %rax
    add     %rsi, %rax
    mov     %rax, 48(%rsp)            # B_row

    # i = 0
    mov     $0, 8(%rsp)

i_loop1:
    mov     8(%rsp), %rax
    cmp     %rbx, %rax
    jge     i_loop1_done

    # a = A[i*K + k]
    mov     8(%rsp), %rax
    imul    24(%rsp), %rax
    add     %rdi, %rax
    mov     0(%rsp), %r10
    shl     $3, %r10
    add     %r10, %rax
    movsd   (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C_row = E + i * C_stride
    mov     8(%rsp), %rax
    imul    40(%rsp), %rax
    add     %r15, %rax
    mov     %rax, 56(%rsp)            # C_row

    # Vectorized j loop (process 4 doubles per iteration)
    mov     %rbp, %rax
    sub     $4, %rax
    jc      scalar_j_loop1            # nj < 4
    mov     %rax, 64(%rsp)            # vector_limit = nj - 4
    xor     %rax, %rax                # j = 0

vector_j_loop1:
    cmp     64(%rsp), %rax
    jg      scalar_j_loop1

    mov     48(%rsp), %r10            # B_row
    vmovupd (%r10, %rax, 8), %ymm1
    mov     56(%rsp), %r11            # C_row
    vmovupd (%r11, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2   # ymm2 = a * b + c
    vmovupd %ymm2, (%r11, %rax, 8)

    add     $4, %rax
    jmp     vector_j_loop1

scalar_j_loop1:
    cmp     %rbp, %rax
    jge     j_loop1_done

    mov     48(%rsp), %r10
    movsd   (%r10, %rax, 8), %xmm1
    mov     56(%rsp), %r11
    movsd   (%r11, %rax, 8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11, %rax, 8)

    inc     %rax
    jmp     scalar_j_loop1

j_loop1_done:
    inc     8(%rsp)                   # i++
    jmp     i_loop1
i_loop1_done:
    inc     0(%rsp)                   # k++
    jmp     k_loop1
k_loop1_done:

    # ============================================================
    # Second matmul: F = C * D   (M=nj, N=nl, K=nm)
    # ============================================================

    # Zero F (nj x nl)
    mov     %rbp, %rax
    imul    %r13, %rax                # total = nj * nl
    test    %rax, %rax
    jz      matmul2_after_zero
    mov     %rdx, %r10                # ptr = F
    vxorpd  %xmm0, %xmm0, %xmm0
zero_F_loop:
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %rax
    jnz     zero_F_loop

matmul2_after_zero:

    # Precompute strides
    mov     %r14, %rax                # K = nm
    shl     $3, %rax
    mov     %rax, 24(%rsp)            # A_stride
    mov     %r13, %rax                # N = nl
    shl     $3, %rax
    mov     %rax, 32(%rsp)            # B_stride
    mov     %rax, 40(%rsp)            # C_stride

    mov     $0, 0(%rsp)               # k = 0

k_loop2:
    mov     0(%rsp), %rax
    cmp     %r14, %rax
    jge     k_loop2_done

    # B_row = D + k * B_stride
    mov     0(%rsp), %rax
    imul    32(%rsp), %rax
    add     %r8, %rax
    mov     %rax, 48(%rsp)            # B_row

    mov     $0, 8(%rsp)               # i = 0

i_loop2:
    mov     8(%rsp), %rax
    cmp     %rbp, %rax
    jge     i_loop2_done

    # a = C[i*K + k] (C matrix in rcx)
    mov     8(%rsp), %rax
    imul    24(%rsp), %rax
    add     %rcx, %rax
    mov     0(%rsp), %r10
    shl     $3, %r10
    add     %r10, %rax
    movsd   (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C_row = F + i * C_stride
    mov     8(%rsp), %rax
    imul    40(%rsp), %rax
    add     %rdx, %rax
    mov     %rax, 56(%rsp)            # C_row

    # Vectorized j loop
    mov     %r13, %rax
    sub     $4, %rax
    jc      scalar_j_loop2
    mov     %rax, 64(%rsp)
    xor     %rax, %rax

vector_j_loop2:
    cmp     64(%rsp), %rax
    jg      scalar_j_loop2

    mov     48(%rsp), %r10
    vmovupd (%r10, %rax, 8), %ymm1
    mov     56(%rsp), %r11
    vmovupd (%r11, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)

    add     $4, %rax
    jmp     vector_j_loop2

scalar_j_loop2:
    cmp     %r13, %rax
    jge     j_loop2_done

    mov     48(%rsp), %r10
    movsd   (%r10, %rax, 8), %xmm1
    mov     56(%rsp), %r11
    movsd   (%r11, %rax, 8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11, %rax, 8)

    inc     %rax
    jmp     scalar_j_loop2

j_loop2_done:
    inc     8(%rsp)
    jmp     i_loop2
i_loop2_done:
    inc     0(%rsp)
    jmp     k_loop2
k_loop2_done:

    # ============================================================
    # Third matmul: G = E * F   (M=ni, N=nl, K=nj)
    # ============================================================

    # Zero G (ni x nl)
    mov     %rbx, %rax
    imul    %r13, %rax                # total = ni * nl
    test    %rax, %rax
    jz      matmul3_after_zero
    mov     %r9, %r10                 # ptr = G
    vxorpd  %xmm0, %xmm0, %xmm0
zero_G_loop:
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    dec     %rax
    jnz     zero_G_loop

matmul3_after_zero:

    # Precompute strides
    mov     %rbp, %rax                # K = nj
    shl     $3, %rax
    mov     %rax, 24(%rsp)            # A_stride
    mov     %r13, %rax                # N = nl
    shl     $3, %rax
    mov     %rax, 32(%rsp)            # B_stride
    mov     %rax, 40(%rsp)            # C_stride

    mov     $0, 0(%rsp)               # k = 0

k_loop3:
    mov     0(%rsp), %rax
    cmp     %rbp, %rax
    jge     k_loop3_done

    # B_row = F + k * B_stride
    mov     0(%rsp), %rax
    imul    32(%rsp), %rax
    add     %rdx, %rax
    mov     %rax, 48(%rsp)            # B_row

    mov     $0, 8(%rsp)               # i = 0

i_loop3:
    mov     8(%rsp), %rax
    cmp     %rbx, %rax
    jge     i_loop3_done

    # a = E[i*K + k] (E in r15)
    mov     8(%rsp), %rax
    imul    24(%rsp), %rax
    add     %r15, %rax
    mov     0(%rsp), %r10
    shl     $3, %r10
    add     %r10, %rax
    movsd   (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # C_row = G + i * C_stride
    mov     8(%rsp), %rax
    imul    40(%rsp), %rax
    add     %r9, %rax
    mov     %rax, 56(%rsp)            # C_row

    # Vectorized j loop
    mov     %r13, %rax
    sub     $4, %rax
    jc      scalar_j_loop3
    mov     %rax, 64(%rsp)
    xor     %rax, %rax

vector_j_loop3:
    cmp     64(%rsp), %rax
    jg      scalar_j_loop3

    mov     48(%rsp), %r10
    vmovupd (%r10, %rax, 8), %ymm1
    mov     56(%rsp), %r11
    vmovupd (%r11, %rax, 8), %ymm2
    vfmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)

    add     $4, %rax
    jmp     vector_j_loop3

scalar_j_loop3:
    cmp     %r13, %rax
    jge     j_loop3_done

    mov     48(%rsp), %r10
    movsd   (%r10, %rax, 8), %xmm1
    mov     56(%rsp), %r11
    movsd   (%r11, %rax, 8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11, %rax, 8)

    inc     %rax
    jmp     scalar_j_loop3

j_loop3_done:
    inc     8(%rsp)
    jmp     i_loop3
i_loop3_done:
    inc     0(%rsp)
    jmp     k_loop3
k_loop3_done:

    # --- Epilogue ---
    add     $80, %rsp                 # deallocate temporaries
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm3, .-mm3
