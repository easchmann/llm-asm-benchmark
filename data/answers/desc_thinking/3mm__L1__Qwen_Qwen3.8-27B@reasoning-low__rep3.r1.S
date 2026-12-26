.text
.globl mm3

mm3:
    push %rbp
    mov %rsp, %rbp
    sub $0x70, %rsp

    # Save all arguments to local slots
    # -8:  ni, -16: nj, -24: nk, -32: nl, -40: nm
    # -48: E, -56: A, -64: B, -72: F, -80: C, -88: D, -96: G
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movq %r8,  -40(%rbp)
    movq %r9,  -48(%rbp)
    movq 16(%rbp),  -56(%rbp)
    movq 24(%rbp),  -64(%rbp)
    movq 32(%rbp),  -72(%rbp)
    movq 40(%rbp),  -80(%rbp)
    movq 48(%rbp),  -88(%rbp)
    movq 56(%rbp),  -96(%rbp)

    # =============================================
    # Step 1: E = A * B  (ni×nk)·(nk×nj) → ni×nj
    # =============================================
    movq $0, %r10                    # i = 0
.Le_i_test:
    movq -8(%rbp), %rax
    cmpq %rax, %r10
    jge .Le_done
.Le_i_body:
    # Precompute i*nk
    movq -24(%rbp), %rax
    imulq %r10, %rax
    movq %rax, -104(%rbp)           # save i*nk

    movq $0, %r11                    # j = 0
.Le_j_test:
    movq -16(%rbp), %rax
    cmpq %rax, %r11
    jge .Le_i_next
.Le_j_body:
    xorpd %xmm0, %xmm0              # sum = 0.0
    movq $0, %rdx                    # k = 0
.Le_k_test:
    movq -24(%rbp), %rax
    cmpq %rax, %rdx
    jge .Le_j_store
.Le_k_body:
    # A[i*nk + k]
    movq -56(%rbp), %rax
    movq -104(%rbp), %rcx
    addq %rdx, %rcx
    movsd (%rax, %rcx, 8), %xmm1
    # B[k*nj + j]
    movq -16(%rbp), %rax
    imulq %rdx, %rax
    addq %r11, %rax
    movq -64(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm2
    # sum += A[i*nk+k] * B[k*nj+j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .Le_k_test
.Le_j_store:
    # E[i*nj + j] = sum
    movq -16(%rbp), %rax
    imulq %r10, %rax
    addq %r11, %rax
    movq -48(%rbp), %rcx
    movsd %xmm0, (%rcx, %rax, 8)
    incq %r11
    jmp .Le_j_test
.Le_i_next:
    incq %r10
    jmp .Le_i_test
.Le_done:

    # =============================================
    # Step 2: F = C * D  (nj×nm)·(nm×nl) → nj×nl
    # =============================================
    movq $0, %r10                    # i = 0
.Lf_i_test:
    movq -16(%rbp), %rax
    cmpq %rax, %r10
    jge .Lf_done
.Lf_i_body:
    # Precompute i*nm
    movq -40(%rbp), %rax
    imulq %r10, %rax
    movq %rax, -104(%rbp)           # save i*nm

    movq $0, %r11                    # j = 0
.Lf_j_test:
    movq -32(%rbp), %rax
    cmpq %rax, %r11
    jge .Lf_i_next
.Lf_j_body:
    xorpd %xmm0, %xmm0
    movq $0, %rdx
.Lf_k_test:
    movq -40(%rbp), %rax
    cmpq %rax, %rdx
    jge .Lf_j_store
.Lf_k_body:
    # C[i*nm + k]
    movq -80(%rbp), %rax
    movq -104(%rbp), %rcx
    addq %rdx, %rcx
    movsd (%rax, %rcx, 8), %xmm1
    # D[k*nl + j]
    movq -32(%rbp), %rax
    imulq %rdx, %rax
    addq %r11, %rax
    movq -88(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .Lf_k_test
.Lf_j_store:
    # F[i*nl + j] = sum
    movq -32(%rbp), %rax
    imulq %r10, %rax
    addq %r11, %rax
    movq -72(%rbp), %rcx
    movsd %xmm0, (%rcx, %rax, 8)
    incq %r11
    jmp .Lf_j_test
.Lf_i_next:
    incq %r10
    jmp .Lf_i_test
.Lf_done:

    # =============================================
    # Step 3: G = E * F  (ni×nj)·(nj×nl) → ni×nl
    # =============================================
    movq $0, %r10                    # i = 0
.Lg_i_test:
    movq -8(%rbp), %rax
    cmpq %rax, %r10
    jge .Lg_done
.Lg_i_body:
    # Precompute i*nj
    movq -16(%rbp), %rax
    imulq %r10, %rax
    movq %rax, -104(%rbp)           # save i*nj

    movq $0, %r11                    # j = 0
.Lg_j_test:
    movq -32(%rbp), %rax
    cmpq %rax, %r11
    jge .Lg_i_next
.Lg_j_body:
    xorpd %xmm0, %xmm0
    movq $0, %rdx
.Lg_k_test:
    movq -16(%rbp), %rax
    cmpq %rax, %rdx
    jge .Lg_j_store
.Lg_k_body:
    # E[i*nj + k]
    movq -48(%rbp), %rax
    movq -104(%rbp), %rcx
    addq %rdx, %rcx
    movsd (%rax, %rcx, 8), %xmm1
    # F[k*nl + j]
    movq -32(%rbp), %rax
    imulq %rdx, %rax
    addq %r11, %rax
    movq -72(%rbp), %rcx
    movsd (%rcx, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    jmp .Lg_k_test
.Lg_j_store:
    # G[i*nl + j] = sum
    movq -32(%rbp), %rax
    imulq %r10, %rax
    addq %r11, %rax
    movq -96(%rbp), %rcx
    movsd %xmm0, (%rcx, %rax, 8)
    incq %r11
    jmp .Lg_j_test
.Lg_i_next:
    incq %r10
    jmp .Lg_i_test
.Lg_done:

    leave
    ret
