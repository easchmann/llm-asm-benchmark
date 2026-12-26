    .text
    .globl mm2
    .type mm2, @function

# mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
# System V x86-64:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   %rsp+0 = tmp, %rsp+8 = A, %rsp+16 = B, %rsp+24 = C, %rsp+32 = D

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx

    # Save register arguments
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl

    # Save alpha, beta to stack (we will need them later)
    # After 8 pushes, rsp has changed.
    # Original args were at old_rsp+0..32.
    # Current rsp = old_rsp - 64
    # So tmp  = rsp+64, A = rsp+72, B = rsp+80, C = rsp+88, D = rsp+96

    # Store alpha and beta at convenient stack locations
    movsd   %xmm0, 32(%rsp)    # save alpha at rsp+32
    movsd   %xmm1, 40(%rsp)    # save beta at rsp+40

    # Load pointers from original stack
    movq    64(%rsp), %r10     # r10 = tmp
    movq    72(%rsp), %r11     # r11 = A
    movq    80(%rsp), %rax     # rax = B
    movq    88(%rsp), %rbx     # rbx = C
    movq    96(%rsp), %rbp     # rbp = D

    # =====================================================================
    # Step 1: Compute tmp = alpha * (A * B)
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =====================================================================

    # Loop over i (rows of A / tmp)
    movq    $0, %rcx           # rcx = i
.Louter_i:
    cmpq    %r12, %rcx
    jge     .Ldone_i

    # For row i of A: &A[i][0] = A + i*nk
    # i is in rcx, nk is in r14
    # A_row = r11 + i * nk * 8
    leaq    0(,%rcx,8), %rax       # rax = i * 8 (temporary, not quite right)
    # Better: use multiply
    movq    %rcx, %rax
    imulq   %r14, %rax             # rax = i * nk
    imulq   $8, %rax               # rax = i * nk * 8 (bytes)
    leaq    0(%r11,%rax), %rdx     # rdx = &A[i][0]

    # tmp row: &tmp[i][0] = tmp + i*nj
    movq    %rcx, %rax
    imulq   %r13, %rax             # rax = i * nj
    imulq   $8, %rax               # rax = i * nj * 8
    leaq    0(%r10,%rax), %r8      # r8 = &tmp[i][0]

    # j loop: for j = 0 to nj-1
    movq    $0, %rsi               # rsi = j
.Lj_loop:
    cmpq    %r13, %rsi
    jge     .Lj_done

    # Reset accumulator for tmp[i][j]
    xorpd   %xmm2, %xmm2

    # k loop: for k = 0 to nk-1
    movq    $0, %r9                # r9 = k
.Lk_loop:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load A[i][k] = A_row + k
    leaq    0(%rdx,%r9,8), %rsi
    movsd   (%rsi), %xmm3

    # Load B[k][j] = B + k*nj + j
    # B is in rax (wait, rax was used above, let me reload)
    # Actually, I need B pointer. Let me reload B from stack.
    # B = rsp+80
    movq    80(%rsp), %rax
    # B[k][j] = rax + k*nj*8 + j*8
    movq    %r9, %rtmp
    imulq   %r13, %rtmp            # rtmp = k * nj
    imulq   $8, %rtmp
    leaq    0(%rax,%rtmp), %rtmp
    leaq    0(%rtmp,%rsi,8), %rsi
    movsd   (%rsi), %xmm4

    # Multiply and add: xmm2 += xmm3 * xmm4
    movsd   %xmm3, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    incq    %r9
    jmp     .Lk_loop
.Lk_done:

    # Scale by alpha and store to tmp[i][j]
    movsd   32(%rsp), %xmm5
    mulsd   %xmm5, %xmm2

    # Store to tmp[i][j]
    # tmp[i][j] = r8 + j*8
    leaq    0(%r8,%rsi,8), %rsi
    movsd   %xmm2, (%rsi)

    incq    %rsi
    jmp     .Lj_loop
.Lj_done:

    incq    %rcx
    jmp     .Louter_i
.Ldone_i:

    # =====================================================================
    # Step 2: D = beta * D + tmp * C
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # D[i][j] = beta * D[i][j] + sum_m tmp[i][m] * C[m][j]
    # =====================================================================

    # Loop over i
    movq    $0, %rcx           # rcx = i
.Louter_i2:
    cmpq    %r12, %rcx
    jge     .Ldone_i2

    # For row i of tmp: &tmp[i][0] = tmp + i*nj
    movq    %rcx, %rax
    imulq   %r13, %rax             # rax = i * nj
    imulq   $8, %rax               # rax = i * nj * 8
    leaq    0(%r10,%rax), %rdx     # rdx = &tmp[i][0]

    # D row: &D[i][0] = D + i*nl
    movq    %rcx, %rax
    imulq   %r15, %rax             # rax = i * nl
    imulq   $8, %rax               # rax = i * nl * 8
    leaq    0(%rbp,%rax), %r8      # r8 = &D[i][0]

    # j loop: for j = 0 to nl-1
    movq    $0, %rsi               # rsi = j
.Lj_loop2:
    cmpq    %r15, %rsi
    jge     .Lj_done2

    # Load D[i][j] and scale by beta
    # D[i][j] = r8 + j*8
    leaq    0(%r8,%rsi,8), %rtmp
    movsd   (%rtmp), %xmm3
    movsd   40(%rsp), %xmm5        # beta
    mulsd   %xmm5, %xmm3           # xmm3 = beta * D[i][j]

    # Now accumulate sum_m tmp[i][m] * C[m][j]
    xorpd   %xmm2, %xmm2           # accumulator = 0

    # m loop: for m = 0 to nj-1
    movq    $0, %r9                # r9 = m
.Lm_loop:
    cmpq    %r13, %r9
    jge     .Lm_done

    # Load tmp[i][m] = rdx + m*8
    leaq    0(%rdx,%r9,8), %rtmp
    movsd   (%rtmp), %xmm4

    # Load C[m][j] = C + m*nl + j
    # C is in rbx
    movq    %r9, %rax
    imulq   %r15, %rax             # rax = m * nl
    imulq   $8, %rax
    leaq    0(%rbx,%rax), %rax
    leaq    0(%rax,%rsi,8), %rtmp
    movsd   (%rtmp), %xmm5

    # Accumulate: xmm2 += xmm4 * xmm5
    movsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm2

    incq    %r9
    jmp     .Lm_loop
.Lm_done:

    # D[i][j] = beta*D[i][j] + sum
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%r8,%rsi,8)

    incq    %rsi
    jmp     .Lj_loop2
.Lj_done2:

    incq    %rcx
    jmp     .Louter_i2
.Ldone_i2:

    # Epilogue: restore and return
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
