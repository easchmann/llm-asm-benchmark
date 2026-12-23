# x86-64 Linux, System V calling convention
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes (48 bytes), original stack args:
    # B at rsp+56, C at rsp+64, D at rsp+72
    movq    56(%rsp), %r10     # r10 = B
    movq    64(%rsp), %r11     # r11 = C
    movq    72(%rsp), %r12     # r12 = D

    # Save sizes
    movq    %rdi, %r14         # r14 = ni
    movq    %rsi, %r15         # r15 = nj
    movq    %rdx, %rbx         # rbx = nk
    movq    %rcx, %r13         # r13 = nl

    # xmm0 = alpha, xmm1 = beta (preserved)
    # r8 = tmp, r9 = A

    # ==================== PHASE 1: tmp = alpha * A * B ====================
    testq   %rbx, %rbx
    je      .Lphase2
    testq   %r15, %r15
    je      .Lphase2

    xorl    %esi, %esi         # i = 0
.Lp1_i:
    cmpq    %r14, %rsi
    jge     .Lphase2

    # Compute row pointers for this i
    # A_row = A + i * nk * 8
    # tmp_row = tmp + i * nj * 8
    imulq   %rbx, %rsi         # rsi = i * nk
    leaq    (%r9,%rsi,8), %rax # rax = A_row pointer
    movq    %rsi, %rcx
    imulq   %r15, %rcx         # rcx = i * nj (temp, nl saved in r13)
    leaq    (%r8,%rcx,8), %rcx # rcx = tmp_row pointer

    # Zero out tmp row: tmp_row[0..nj-1] = 0
    xorl    %eax, %eax         # j = 0
    xorpd   %xmm0              # Will use xmm0 carefully; actually let's use a different reg
    # Let me use a loop to zero
    xorl    %ebp, %ebp         # j = 0
.Lzero_row:
    cmpq    %r15, %rbp
    jge     .Lzero_done
    movsd   %xmm6, (rcx,%rbp,8)
    incq    %rbp
    jmp     .Lzero_row
.Lzero_done:

    # k = 0 to nk-1
    xorl    %ebp, %ebp         # k = 0
.Lp1_k:
    cmpq    %rbx, %rbp
    jge     .Lp1_next_i

    # Load A[i][k]
    # A_row is in rax, k is in rbp
    movsd   (rax,%rbp,8), %xmm5

    # Multiply by alpha
    mulsd   %xmm0, %xmm5

    # For each j in 0..nj-1: tmp[i][j] += xmm5 * B[k][j]
    xorl    %eax, %eax         # j = 0
.Lp1_j_inner:
    cmpq    %r15, %rax
    jge     .Lp1_next_k

    # B[k][j]: B + (k*nj + j)*8
    # B is in r10
    # offset = (k*nj + j)
    # k is in rbp (original k, but we've been using rbp... let me save it)
    # Actually rbp is k from the outer loop. Let me save it.
    movq    %rbp, %r14         # temp save k
    imulq   %r15, %r14         # r14 = k * nj
    addq    %rax, %r14         # r14 = k*nj + j
    leaq    (%r10,%r14,8), %r14 # r14 = &B[k][j]
    movsd   (%r14), %xmm6
    mulsd   %xmm5, %xmm6
    # tmp_row[j] += xmm6
    # tmp_row is in rcx, j is in rax
    addsd   (rcx,%rax,8), %xmm6
    movsd   %xmm6, (rcx,%rax,8)

    incq    %rax
    jmp     .Lp1_j_inner

.Lp1_next_k:
    incq    %rbp               # k++
    jmp     .Lp1_k

.Lp1_next_i:
    incq    %rsi               # i++
    jmp     .Lp1_i

    # ==================== PHASE 2: D = beta * D + tmp * C ====================
.Lphase2:
    testq   %r15, %r15
    je      .Ldone
    testq   %r13, %r13
    je      .Ldone

    xorl    %esi, %esi         # i = 0
.Lp2_i:
    cmpq    %r14, %rsi
    jge     .Ldone

    # tmp_row = tmp + i * nj * 8
    # D_row = D + i * nl * 8
    imulq   %r15, %rsi         # rsi = i * nj
    leaq    (%r8,%rsi,8), %rax # rax = tmp_row
    movq    %rsi, %rcx
    imulq   %r13, %rcx         # rcx = i * nl
    leaq    (%r12,%rcx,8), %rcx # rcx = D_row

    # First scale D_row by beta: D[i][l] *= beta
    xorl    %eax, %eax         # l = 0
.Lscale_d:
    cmpq    %r13, %rax
    jge     .Lscale_done
    movsd   (rcx,%rax,8), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, (rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_d
.Lscale_done:

    # Now for each j in 0..nj-1: D_row[l] += tmp_row[j] * C[j][l] for all l
    xorl    %ebp, %ebp         # j = 0
.Lp2_j:
    cmpq    %r15, %rbp
    jge     .Lp2_next_i

    # Load tmp[i][j]
    movsd   (rax,%rbp,8), %xmm5

    # For each l in 0..nl-1: D_row[l] += xmm5 * C[j][l]
    xorl    %eax, %eax         # l = 0
.Lp2_l_inner:
    cmpq    %r13, %rax
    jge     .Lp2_next_j

    # C[j][l]: C + (j*nl + l)*8
    # C is in r11, j is in rbp, l is in rax
    imulq   %r13, %rbp         # Wait, rbp is j. Need to save it.
    # Let me use a temp register
    # Actually let me compute C[j][l] differently
    # C_row_j = C + j * nl * 8
    # I need j*nl. j is in rbp.
    # Let me save rbp
    movq    %rbp, %r14
    imulq   %r13, %r14         # r14 = j * nl
    leaq    (%r11,%r14,8), %r14 # r14 = C_row_j
    movsd   (r14,%rax,8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   (rcx,%rax,8), %xmm6
    movsd   %xmm6, (rcx,%rax,8)

    incq    %rax
    jmp     .Lp2_l_inner

.Lp2_next_j:
    incq    %rbp               # j++
    jmp     .Lp2_j

.Lp2_next_i:
    incq    %rsi               # i++
    jmp     .Lp2_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
