.section .text
.global cholesky
.type cholesky, @function
cholesky:
    # Input: rdi = n (long), rsi = A (double*)
    # Return: rax = 0 on success, k+1 on failure (1-indexed)

    # Save n and A in non-volatile registers (we use caller-saved but preserve logic)
    mov     %rdi, %r8          # r8 = n
    mov     %rsi, %r9          # r9 = A

    # Zero constant in xmm13 (caller-saved, but we don't call functions)
    vxorpd  %xmm13, %xmm13, %xmm13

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
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar tail accumulator
    xor     %rsi, %rsi              # rsi = j = 0

    test    %rcx, %rcx
    je      .compute_diag           # k == 0 -> no sum

.dot_loop:
    lea     4(%rsi), %rax
    cmp     %rax, %rcx
    jg      .dot_tail               # less than 4 elements left
    vmovupd (%r10,%rsi,8), %ymm1    # load 4 elements
    vmulpd  %ymm1, %ymm1, %ymm1     # square
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    add     $4, %rsi
    jmp     .dot_loop

.dot_tail:
    cmp     %rsi, %rcx
    jge     .compute_diag
    vmovsd  (%r10,%rsi,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm3
    inc     %rsi
    jmp     .dot_tail

.compute_diag:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm3, %xmm0            # add tail

    # Load diagonal A[k][k]
    vmovsd  (%r10,%rcx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     # diag = A[k][k] - sum

    # Check positive definiteness (diag > 0)
    vucomisd %xmm13, %xmm1          # compare diag with 0
    jbe     .not_pd                 # diag <= 0 or NaN

    # Compute L_kk = sqrt(diag)
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rcx,8)    # store L_kk
    vmovapd %xmm1, %xmm4            # keep L_kk in xmm4 for division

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
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %xmm7, %xmm7, %xmm7     # tail accumulator
    xor     %rsi, %rsi              # j = 0

    test    %rcx, %rcx
    je      .compute_update         # k == 0 -> empty sum

.dot_loop_i:
    lea     4(%rsi), %rax
    cmp     %rax, %rcx
    jg      .dot_tail_i
    vmovupd (%r10,%rsi,8), %ymm1    # row k
    vmovupd (%r11,%rsi,8), %ymm2    # row i
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = row_k * row_i
    vaddpd  %ymm2, %ymm5, %ymm5     # accumulate
    add     $4, %rsi
    jmp     .dot_loop_i

.dot_tail_i:
    cmp     %rsi, %rcx
    jge     .compute_update
    vmovsd  (%r10,%rsi,8), %xmm1
    vmovsd  (%r11,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     # xmm2 = xmm1 * xmm2
    addsd   %xmm2, %xmm7
    inc     %rsi
    jmp     .dot_tail_i

.compute_update:
    # Horizontal sum of ymm5 -> xmm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    addsd   %xmm7, %xmm5            # add tail

    # Load A[i][k], compute L_ik = (A[i][k] - sum) / L_kk
    vmovsd  (%r11,%rcx,8), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vdivsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rcx,8)    # store L_ik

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
