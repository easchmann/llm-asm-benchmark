    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+56]=A, [rsp+64]=B, [rsp+72]=F, [rsp+80]=C, [rsp+88]=D, [rsp+96]=G

    # Save all sizes and pointers to stack to be safe
    movq    %rdi, 8(%rsp)     # ni
    movq    %rsi, 16(%rsp)    # nj
    movq    %rdx, 24(%rsp)    # nk
    movq    %rcx, 32(%rsp)    # nl
    movq    %r8, 40(%rsp)     # nm
    movq    %r9, 48(%rsp)     # E

    # --- GEMM 1: E = A * B ---
    # m = ni, n = nj, k = nk
    # A = [rsp+56], B = [rsp+64], E = [rsp+48]

    movq    8(%rsp), %r10     # m = ni
    movq    16(%rsp), %r8     # n = nj
    movq    24(%rsp), %r9     # k = nk
    movq    56(%rsp), %r14    # A
    movq    64(%rsp), %r15    # B
    movq    48(%rsp), %rbx    # E (C in gemm)

    xorl    %esi, %esi
.Lg1_i:
    cmpq    %r10, %rsi
    jge     .Lg1_done

    # A_row = A + i * nk * 8
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax
    shlq    $3, %rax
    addq    %r14, %rax        # rax = A_row

    # C_row = E + i * nj * 8
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx        # rdx = C_row

    xorl    %edi, %edi
.Lg1_j:
    cmpq    %r8, %rdi
    jge     .Lg1_i_next

    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lg1_k:
    cmpq    %r9, %rcx
    jge     .Lg1_k_done

    # A[i][k]
    movsd   (%rax, %rcx, 8), %xmm1

    # B[k][j] = B + (k * nj + j) * 8
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13
    addq    %rdi, %r13
    shlq    $3, %r13
    addq    %r15, %r13

    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lg1_k
.Lg1_k_done:

    # Store to E[i][j] = C_row + j * 8
    movsd   %xmm0, (%rdx, %rdi, 8)

    incq    %rdi
    jmp     .Lg1_j
.Lg1_i_next:
    incq    %rsi
    jmp     .Lg1_i
.Lg1_done:

    # --- GEMM 2: F = C * D ---
    # m = nj, n = nl, k = nm
    # C = [rsp+80], D = [rsp+88], F = [rsp+72]

    movq    16(%rsp), %r10    # m = nj
    movq    32(%rsp), %r8     # n = nl
    movq    40(%rsp), %r9     # k = nm
    movq    80(%rsp), %r14    # C
    movq    88(%rsp), %r15    # D
    movq    72(%rsp), %rbx    # F

    xorl    %esi, %esi
.Lg2_i:
    cmpq    %r10, %rsi
    jge     .Lg2_done

    # C_row = C + i * nm * 8
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax
    shlq    $3, %rax
    addq    %r14, %rax        # rax = C_row

    # F_row = F + i * nl * 8
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx        # rdx = F_row

    xorl    %edi, %edi
.Lg2_j:
    cmpq    %r8, %rdi
    jge     .Lg2_i_next

    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lg2_k:
    cmpq    %r9, %rcx
    jge     .Lg2_k_done

    # C[i][k]
    movsd   (%rax, %rcx, 8), %xmm1

    # D[k][j] = D + (k * nl + j) * 8
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13
    addq    %rdi, %r13
    shlq    $3, %r13
    addq    %r15, %r13

    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lg2_k
.Lg2_k_done:

    # Store to F[i][j]
    movsd   %xmm0, (%rdx, %rdi, 8)

    incq    %rdi
    jmp     .Lg2_j
.Lg2_i_next:
    incq    %rsi
    jmp     .Lg2_i
.Lg2_done:

    # --- GEMM 3: G = E * F ---
    # m = ni, n = nl, k = nj
    # E = [rsp+48], F = [rsp+72], G = [rsp+96]

    movq    8(%rsp), %r10     # m = ni
    movq    32(%rsp), %r8     # n = nl
    movq    16(%rsp), %r9     # k = nj
    movq    48(%rsp), %r14    # E
    movq    72(%rsp), %r15    # F
    movq    96(%rsp), %rbx    # G

    xorl    %esi, %esi
.Lg3_i:
    cmpq    %r10, %rsi
    jge     .Lg3_done

    # E_row = E + i * nj * 8
    movq    %r9, %rax
    imulq   %rsi, %rax, %rax
    shlq    $3, %rax
    addq    %r14, %rax        # rax = E_row

    # G_row = G + i * nl * 8
    movq    %r8, %rdx
    imulq   %rsi, %rdx, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx        # rdx = G_row

    xorl    %edi, %edi
.Lg3_j:
    cmpq    %r8, %rdi
    jge     .Lg3_i_next

    xorpd   %xmm0, %xmm0
    xorl    %ecx, %ecx
.Lg3_k:
    cmpq    %r9, %rcx
    jge     .Lg3_k_done

    # E[i][k]
    movsd   (%rax, %rcx, 8), %xmm1

    # F[k][j] = F + (k * nl + j) * 8
    movq    %r8, %r13
    imulq   %rcx, %r13, %r13
    addq    %rdi, %r13
    shlq    $3, %r13
    addq    %r15, %r13

    mulsd   (%r13), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lg3_k
.Lg3_k_done:

    # Store to G[i][j]
    movsd   %xmm0, (%rdx, %rdi, 8)

    incq    %rdi
    jmp     .Lg3_j
.Lg3_i_next:
    incq    %rsi
    jmp     .Lg3_i
.Lg3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
