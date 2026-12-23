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

    # Save alpha, beta (we'll reload from xmm, but need to save since we use xmm regs)
    # For now, keep alpha in xmm0, beta in xmm1, but we may need to preserve them.
    # Let's save them to stack.
    movsd   %xmm0, 32(%rsp)    # save alpha
    movsd   %xmm1, 40(%rsp)    # save beta

    # Load pointers from original stack
    # After 8 pushes, rsp has changed. Original args were at old_rsp+0..32.
    # Current rsp = old_rsp - 64 (8 pushes * 8 bytes)
    # So tmp  = (rsp+64)+0  = rsp+64
    # A      = rsp+72
    # B      = rsp+80
    # C      = rsp+88
    # D      = rsp+96

    movq    64(%rsp), %r10     # r10 = tmp
    movq    72(%rsp), %r11     # r11 = A
    movq    80(%rsp), %rax     # rax = B
    movq    88(%rsp), %rbx     # rbx = C
    movq    96(%rsp), %r9      # r9 = D (reuse r9 since we saved it... wait no)
    # Actually I didn't save r9. Let me use rbp for D.
    movq    96(%rsp), %rbp     # rbp = D

    # Reload alpha, beta
    movsd   32(%rsp), %xmm0    # xmm0 = alpha
    movsd   40(%rsp), %xmm1    # xmm1 = beta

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

    # For row i of A: A + i*nk
    leaq    0(%r11,%rcx,%r14), %rdx   # rdx = &A[i][0]  (A + i*nk)
    # tmp row: tmp + i*nj
    leaq    0(%r10,%rcx,%r13), %rax   # rax = &tmp[i][0] (tmp + i*nj)

    # Initialize tmp[i][j] = 0 for all j
    movq    %r13, %r8
    xorl    %ecx, %ecx
.Linit_tmp:
    cmpq    %r13, %r8
    jge     .Linit_done
    movl    $0, (%rax,%rcx,8)    # zero out tmp[i][j]
    # Actually, use movq $0 or xorpd. Let's use movq $0.
    leaq    0(%rax,%rcx,8), %rsi
    movq    $0, (%rsi)
    incq    %rcx
    jmp     .Linit_tmp
.Linit_done:
    xorl    %rcx, %rcx           # reset rcx for j loop

    # j loop: accumulate over k
    movq    %r13, %r8            # r8 = nj, j goes 0 to nj-1
.Lj_loop:
    cmpq    %r13, %r8
    jge     .Lj_done

    # For tmp[i][j]: sum over k of A[i][k] * B[k][j]
    # Reset accumulator
    xorpd   %xmm2, %xmm2         # xmm2 = 0.0 (accumulator)

    # k loop
    movq    %r14, %r9            # r9 = nk, k goes 0 to nk-1
.Lk_loop:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load A[i][k]
    leaq    0(%rdx,%rcx,8), %rsi   # &A[i][k] = A + i*nk + k
    movsd   (%rsi), %xmm3           # xmm3 = A[i][k]

    # Load B[k][j]
    # B + k*nj + j
    leaq    0(%rax,%r9,%r13,%r8,8), %rsi
    movsd   (%rsi), %xmm4           # xmm4 = B[k][j]

    # Multiply and add: xmm2 += xmm3 * xmm4
    movsd   %xmm3, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2

    incq    %r9
    jmp     .Lk_loop
.Lk_done:

    # Scale by alpha: xmm2 *= alpha
    mulsd   32(%rsp), %xmm2

    # Store to tmp[i][j]
    leaq    0(%r10,%rcx,8,%r8,8), %rsi
    # tmp + i*nj + j
    leaq    0(%r10,%rcx,%r13,%r8,8), %rsi
    movsd   %xmm2, (%rsi)

    incq    %r8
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
    xorl    %ecx, %ecx           # i = 0
.Louter_i2:
    cmpq    %r12, %rcx
    jge     .Ldone_i2

    # For row i of tmp: tmp + i*nj
    leaq    0(%r10,%rcx,%r13), %rdx   # rdx = &tmp[i][0]
    # D row: D + i*nl
    leaq    0(%rbp,%rcx,%r15), %rax   # rax = &D[i][0]

    # j loop (columns of D, 0 to nl-1)
    movq    %r15, %r8            # r8 = nl
    xorl    %eax, %eax           # j = 0 (use eax for j)
.Lj_loop2:
    cmpq    %r15, %r8
    jge     .Lj_done2

    # For D[i][j]: beta * D[i][j] + sum_m tmp[i][m] * C[m][j]

    # Load D[i][j] and scale by beta
    leaq    0(%rbp,%rcx,%r15,%r8,8), %rsi
    # Actually: D + i*nl + j
    leaq    0(%rbp,%rcx,%r15), %rsi
    leaq    0(%rsi,%r8,8), %rsi
    movsd   (%rsi), %xmm3
    mulsd   40(%rsp), %xmm3      # xmm3 = beta * D[i][j]

    # Now accumulate sum_m tmp[i][m] * C[m][j]
    xorpd   %xmm2, %xmm2         # accumulator = 0

    # m loop: m goes 0 to nj-1
    movq    %r13, %r9            # r9 = nj
.Lm_loop:
    cmpq    %r13, %r9
    jge     .Lm_done

    # Load tmp[i][m]
    leaq    0(%rdx,%r9,8), %rsi
    movsd   (%rsi), %xmm4

    # Load C[m][j]
    # C + m*nl + j
    leaq    0(%rbx,%r9,%r15,%r8,8), %rsi
    movsd   (%rsi), %xmm5

    # Accumulate: xmm2 += xmm4 * xmm5
    movsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm2

    incq    %r9
    jmp     .Lm_loop
.Lm_done:

    # D[i][j] = beta*D[i][j] + sum
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%rbp,%rcx,%r15,%r8,8)

    incq    %r8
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
