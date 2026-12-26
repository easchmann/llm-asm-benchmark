.section .text
.global cholesky
.type cholesky, @function
cholesky:
    # rdi = n (long), rsi = A (double*)
    # Return: rax = 0 on success, k+1 on failure (1-indexed)

    mov     %rdi, %r8          # r8 = n
    mov     %rsi, %r9          # r9 = A

    # Zero constant in xmm4
    vxorpd  %xmm4, %xmm4, %xmm4

    # Outer loop over k (columns)
    xor     %rcx, %rcx         # rcx = k = 0

.outer_loop:
    cmp     %rcx, %r8
    jge     .success           # k >= n -> done

    # Compute base pointer of row k: A + k * n * 8
    mov     %rcx, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r10     # r10 = &A[k][0]

    # ---------------------------------------------------------
    # Compute dot product of row k with itself (j = 0 .. k-1)
    # ---------------------------------------------------------
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0
    xor     %rsi, %rsi              # rsi = j = 0

    test    %rcx, %rcx
    je      .compute_diag           # k == 0 -> no sum

.dot_loop:
    vmovsd  (%r10,%rsi,8), %xmm1    # load L[k][j]
    mulsd   %xmm1, %xmm1            # square
    addsd   %xmm1, %xmm0            # accumulate
    inc     %rsi
    cmp     %rsi, %rcx
    jl      .dot_loop

.compute_diag:
    # Load diagonal A[k][k]
    vmovsd  (%r10,%rcx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     # diag = A[k][k] - sum

    # Check positive definiteness (diag > 0)
    vucomisd %xmm4, %xmm1           # compare diag with 0
    jbe     .not_pd                 # diag <= 0 or NaN

    # Compute L_kk = sqrt(diag)
    vsqrtsd %xmm1, %xmm1, %xmm3     # xmm3 = L_kk
    vmovsd  %xmm3, (%r10,%rcx,8)    # store L_kk

    # ---------------------------------------------------------
    # Update rows i = k+1 .. n-1
    # ---------------------------------------------------------
    mov     %rcx, %rdx
    inc     %rdx                    # i = k+1
    cmp     %rdx, %r8
    jge     .next_k                 # no more rows

.update_loop:
    # Row i base pointer: A + i * n * 8
    mov     %rdx, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r11      # r11 = &A[i][0]

    # Dot product of row i (0..k-1) with row k (0..k-1)
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0
    xor     %rsi, %rsi              # j = 0

    test    %rcx, %rcx
    je      .compute_update         # k == 0 -> empty sum

.dot_loop_i:
    vmovsd  (%r10,%rsi,8), %xmm1    # L[k][j]
    vmovsd  (%r11,%rsi,8), %xmm2    # L[i][j]
    mulsd   %xmm1, %xmm2            # xmm2 = L[k][j] * L[i][j]
    addsd   %xmm2, %xmm0            # accumulate
    inc     %rsi
    cmp     %rsi, %rcx
    jl      .dot_loop_i

.compute_update:
    # Load A[i][k], compute L_ik = (A[i][k] - sum) / L_kk
    vmovsd  (%r11,%rcx,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rcx,8)    # store L_ik

    # Next row
    inc     %rdx
    cmp     %rdx, %r8
    jl      .update_loop

.next_k:
    inc     %rcx
    jmp     .outer_loop

.not_pd:
    mov     %rcx, %rax
    inc     %rax                    # return k+1 (1-indexed)
    jmp     .exit

.success:
    xor     %rax, %rax              # return 0

.exit:
    ret

.size cholesky, .-cholesky
