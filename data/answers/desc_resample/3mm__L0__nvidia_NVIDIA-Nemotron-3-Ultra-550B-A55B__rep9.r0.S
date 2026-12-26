.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Allocate space on stack to save nl and nm (6th and 5th args originally in rcx, r8)
    sub     $16, %rsp
    mov     %rcx, (%rsp)        # save nl
    mov     %r8, 8(%rsp)        # save nm

    # Load stack arguments (after 6 pushes + 16 bytes = 64 bytes offset from original rsp)
    # Original rsp+8 -> A, +16 -> B, +24 -> F, +32 -> C, +40 -> D, +48 -> G
    # Now at rsp+72, +80, +88, +96, +104, +112
    mov     72(%rsp), %r10      # A
    mov     80(%rsp), %r11      # B
    mov     88(%rsp), %r12      # F
    mov     96(%rsp), %r13      # C
    mov     104(%rsp), %r14     # D
    mov     112(%rsp), %r15     # G

    # Register assignment for the three multiplications:
    # rdi = ni (preserved throughout)
    # rbp = nj (bound for all multiplications)
    # rbx = nk (first mult), then reused
    # rcx = nl (second and third)
    # r8  = nm (second)
    # r9  = E (base)
    # r10 = A (first), then C_row (second), then E_row (third)
    # r11 = B (first), then D_row (second), then F_row (third)
    # r12 = F (base, preserved)
    # r13 = C (base, second)
    # r14 = D (base, second)
    # r15 = G (base, third)
    # rax = i loop counter
    # rdx = k loop counter
    # rsi = j loop counter

    mov     %rsi, %rbp          # nj_bound = nj
    mov     %rdx, %rbx          # nk_bound = nk
    # ni in rdi, E in r9, A in r10, B in r11

    #------------------------------------------------------------------
    # First multiplication: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    #------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0
    xor     %rax, %rax                # i = 0
.L1_i_loop:
    cmp     %rdi, %rax
    jge     .L1_i_done

    # E_row = E + i * nj
    mov     %rbp, %rcx
    imul    %rax, %rcx
    add     %r9, %rcx                 # rcx = E_row

    # A_row = A + i * nk
    mov     %rbx, %r8
    imul    %rax, %r8
    add     %r10, %r8                 # r8 = A_row

    # Zero E_row
    xor     %rsi, %rsi
.L1_zero_vec:
    cmp     %rbp, %rsi
    jge     .L1_zero_scalar
    vmovupd %ymm0, (%rcx, %rsi, 8)
    add     $4, %rsi
    jmp     .L1_zero_vec
.L1_zero_scalar:
    cmp     %rbp, %rsi
    jge     .L1_zero_done
    vmovsd  %xmm0, (%rcx, %rsi, 8)
    inc     %rsi
    jmp     .L1_zero_scalar
.L1_zero_done:

    # k loop
    xor     %rdx, %rdx                # k = 0
    mov     %r11, %rax                # B_row = B (k=0)
.L1_k_loop:
    cmp     %rbx, %rdx
    jge     .L1_k_done

    # Load a = A[A_row + k]
    vmovsd  (%r8, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = aaaa

    # j loop (vector)
    xor     %rsi, %rsi
.L1_j_vec:
    cmp     %rbp, %rsi
    jge     .L1_j_scalar
    vmovupd (%rax, %rsi, 8), %ymm2    # load B[k*nj + j]
    vmovupd (%rcx, %rsi, 8), %ymm3    # load E[i*nj + j]
    vmulpd  %ymm1, %ymm2, %ymm2       # ymm2 = a * B
    vaddpd  %ymm2, %ymm3, %ymm3       # ymm3 = E + a*B
    vmovupd %ymm3, (%rcx, %rsi, 8)    # store E
    add     $4, %rsi
    jmp     .L1_j_vec
.L1_j_scalar:
    cmp     %rbp, %rsi
    jge     .L1_j_done
    vmovsd  (%rax, %rsi, 8), %xmm2
    vmovsd  (%rcx, %rsi, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rsi, 8)
    inc     %rsi
    jmp     .L1_j_scalar
.L1_j_done:

    add     %rbp, %rax                # B_row += nj
    inc     %rdx
    jmp     .L1_k_loop
.L1_k_done:

    inc     %rax
    jmp     .L1_i_loop
.L1_i_done:

    #------------------------------------------------------------------
    # Second multiplication: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    #------------------------------------------------------------------
    # Restore nl and nm from stack
    mov     (%rsp), %rcx              # nl_bound
    mov     8(%rsp), %r8              # nm_bound
    # nj_bound in rbp, F_base in r12, C_base in r13, D_base in r14
    # Free registers: rbx, r10, r11, rax, rdx, rsi

    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax                # i = 0
.L2_i_loop:
    cmp     %rbp, %rax
    jge     .L2_i_done

    # F_row = F + i * nl
    mov     %rcx, %rbx
    imul    %rax, %rbx
    add     %r12, %rbx                # rbx = F_row

    # C_row = C + i * nm
    mov     %r8, %r10
    imul    %rax, %r10
    add     %r13, %r10                # r10 = C_row

    # Zero F_row
    xor     %rsi, %rsi
.L2_zero_vec:
    cmp     %rcx, %rsi
    jge     .L2_zero_scalar
    vmovupd %ymm0, (%rbx, %rsi, 8)
    add     $4, %rsi
    jmp     .L2_zero_vec
.L2_zero_scalar:
    cmp     %rcx, %rsi
    jge     .L2_zero_done
    vmovsd  %xmm0, (%rbx, %rsi, 8)
    inc     %rsi
    jmp     .L2_zero_scalar
.L2_zero_done:

    # k loop
    xor     %rdx, %rdx                # k = 0
    mov     %r14, %r11                # D_row = D (k=0)
.L2_k_loop:
    cmp     %r8, %rdx
    jge     .L2_k_done

    # Load c = C[C_row + k]
    vmovsd  (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = cccc

    # j loop (vector)
    xor     %rsi, %rsi
.L2_j_vec:
    cmp     %rcx, %rsi
    jge     .L2_j_scalar
    vmovupd (%r11, %rsi, 8), %ymm2    # load D[k*nl + j]
    vmovupd (%rbx, %rsi, 8), %ymm3    # load F[i*nl + j]
    vmulpd  %ymm1, %ymm2, %ymm2       # ymm2 = c * D
    vaddpd  %ymm2, %ymm3, %ymm3       # ymm3 = F + c*D
    vmovupd %ymm3, (%rbx, %rsi, 8)    # store F
    add     $4, %rsi
    jmp     .L2_j_vec
.L2_j_scalar:
    cmp     %rcx, %rsi
    jge     .L2_j_done
    vmovsd  (%r11, %rsi, 8), %xmm2
    vmovsd  (%rbx, %rsi, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx, %rsi, 8)
    inc     %rsi
    jmp     .L2_j_scalar
.L2_j_done:

    add     %rcx, %r11                # D_row += nl
    inc     %rdx
    jmp     .L2_k_loop
.L2_k_done:

    inc     %rax
    jmp     .L2_i_loop
.L2_i_done:

    #------------------------------------------------------------------
    # Third multiplication: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    #------------------------------------------------------------------
    # ni in rdi, nj in rbp, nl in rcx
    # E_base in r9, F_base in r12, G_base in r15
    # Free registers: rax, rbx, rdx, rsi, r10, r11, r13, r14

    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax                # i = 0
.L3_i_loop:
    cmp     %rdi, %rax
    jge     .L3_i_done

    # G_row = G + i * nl
    mov     %rcx, %rbx
    imul    %rax, %rbx
    add     %r15, %rbx                # rbx = G_row

    # E_row = E + i * nj
    mov     %rbp, %r10
    imul    %rax, %r10
    add     %r9, %r10                 # r10 = E_row

    # Zero G_row
    xor     %rsi, %rsi
.L3_zero_vec:
    cmp     %rcx, %rsi
    jge     .L3_zero_scalar
    vmovupd %ymm0, (%rbx, %rsi, 8)
    add     $4, %rsi
    jmp     .L3_zero_vec
.L3_zero_scalar:
    cmp     %rcx, %rsi
    jge     .L3_zero_done
    vmovsd  %xmm0, (%rbx, %rsi, 8)
    inc     %rsi
    jmp     .L3_zero_scalar
.L3_zero_done:

    # k loop
    xor     %rdx, %rdx                # k = 0
    mov     %r12, %r11                # F_row = F (k=0)
.L3_k_loop:
    cmp     %rbp, %rdx
    jge     .L3_k_done

    # Load e = E[E_row + k]
    vmovsd  (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = eeee

    # j loop (vector)
    xor     %rsi, %rsi
.L3_j_vec:
    cmp     %rcx, %rsi
    jge     .L3_j_scalar
    vmovupd (%r11, %rsi, 8), %ymm2    # load F[k*nl + j]
    vmovupd (%rbx, %rsi, 8), %ymm3    # load G[i*nl + j]
    vmulpd  %ymm1, %ymm2, %ymm2       # ymm2 = e * F
    vaddpd  %ymm2, %ymm3, %ymm3       # ymm3 = G + e*F
    vmovupd %ymm3, (%rbx, %rsi, 8)    # store G
    add     $4, %rsi
    jmp     .L3_j_vec
.L3_j_scalar:
    cmp     %rcx, %rsi
    jge     .L3_j_done
    vmovsd  (%r11, %rsi, 8), %xmm2
    vmovsd  (%rbx, %rsi, 8), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx, %rsi, 8)
    inc     %rsi
    jmp     .L3_j_scalar
.L3_j_done:

    add     %rcx, %r11                # F_row += nl
    inc     %rdx
    jmp     .L3_k_loop
.L3_k_done:

    inc     %rax
    jmp     .L3_i_loop
.L3_i_done:

    # Epilogue
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mm3, .-mm3
