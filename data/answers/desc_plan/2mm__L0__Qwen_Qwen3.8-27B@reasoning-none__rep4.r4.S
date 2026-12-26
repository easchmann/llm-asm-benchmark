.file   "mm2.s"
    .text
    .globl  mm2
    .type   mm2, @function

/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D);
 *
 * System V AMD64 calling convention:
 *   %rdi  = ni
 *   %rsi  = nj
 *   %rdx  = nk
 *   %rcx  = nl
 *   %xmm0 = alpha
 *   %xmm1 = beta
 *   %r8   = tmp
 *   %r9   = A
 *   stack[0] = B
 *   stack[8] = C
 *   stack[16] = D
 */

mm2:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl

    movsd   %xmm0, %xmm7      # alpha
    movsd   %xmm1, %xmm6      # beta

    # Load pointers
    movq    %r8, %r10         # tmp -> r10
    movq    %r9, %r9          # A -> r9 (unchanged)
    movq    8(%rsp), %r11     # B -> r11
    movq    16(%rsp), %r12    # C -> r12? No, r12 is ni.
    # Wait, r12 is ni. I need a register for C.
    # I have r10 (tmp), r11 (B), r9 (A).
    # I need C and D.
    # Let's use rax, rcx, rdx, rsi, rdi, r8, rbp, rsp.
    # rbp is often saved. Let's save rbp too?
    # Or use r8 and r9 and others.
    # Let's save C and D in registers.
    # I have r10 (tmp), r11 (B).
    # Let's use rax for C, rbx for D? rbx is saved.
    # Yes, rbx is saved.
    
    movq    16(%rsp), %rax    # C -> rax
    movq    24(%rsp), %rbx    # D -> rbx
    
    # Now registers:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # r10 = tmp
    # r9  = A
    # r11 = B
    # rax = C
    # rbx = D
    # xmm7 = alpha
    # xmm6 = beta

    # ==================== Phase 1: tmp = alpha * A * B ====================
    xorq    %r13, %r13        # j = 0 (using r13 temporarily? No, r13 is nj. Use rdx)
    xorq    %rdx, %rdx        # j = 0
    xorq    %rdi, %rdi        # i = 0

.Lp1_i:
    # A_row = A + i * nk * 8
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%r9, %rcx, 8), %r8   # r8 = A_row

    # tmp_row = tmp + i * nj * 8
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx, 8), %r15 # r15 = tmp_row? No, r15 is nl.
    # I need a scratch register.
    # Let's use rsi for tmp_row.
    leaq    (%r10, %rcx, 8), %rsi

    xorq    %rdx, %rdx        # j = 0
.Lp1_j:
    # B_col = B + j * 8
    leaq    (%r11, %rdx, 8), %rax  # rax = B_col? No, rax is C.
    # I can't clobber rax (C) and rbx (D) yet.
    # But I don't need C and D in Phase 1.
    # I can clobber rax and rbx in Phase 1, as long as I restore them?
    # No, I loaded C and D from stack. If I clobber them, I lose them.
    # I must save C and D if I clobber rax/rbx.
    # Or use other registers.
    # I have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15.
    # r12-r15 are sizes.
    # r9, r10, r11 are A, tmp, B.
    # I need a register for C and D.
    # Let's save C and D on stack?
    # Or, let's just use rax and rbx for C and D, and save them in r12/r13? No, those are sizes.
    # I have no more callee-saved registers unless I save rbp, r13, r14, r15, r12, rbx.
    # I saved rbx, r12-r15.
    # I can use rsi, rdi, rdx, rcx, rax, r8, r9, r10, r11.
    # r9=A, r10=tmp, r11=B.
    # I need C and D.
    # Let's use rsi for C and rdi for D?
    # But rdi is i loop counter.
    # Let's use rsi for C, and r12 for D? No r12 is ni.
    # This is getting messy. Let's save C and D in the stack frame?
    # Or, let's just reload them from stack when needed in Phase 2?
    # Yes, reload C and D from stack in Phase 2.
    # So in Phase 1, I can freely clobber rax, rbx, rcx, rdx, rsi, rdi, r8.
    # But r8 is used for A_row.
    # Let's use:
    # r8 = A_row
    # rsi = tmp_row
    # rax = B_col
    # rcx = k
    # rdx = j
    # rdi = i

    leaq    (%r11, %rdx, 8), %rax  # rax = B_col

    xorq    %rcx, %rcx        # k = 0
    xorpd   %xmm0, %xmm0      # acc = 0
.Lp1_k:
    movsd   (%r8, %rcx, 8), %xmm1   # A[i][k]
    movsd   (%rax, %rcx, %r13, 8), %xmm2  # B[k][j] = B_col + k * nj * 8
    mulsd   %xmm2, %xmm1
    mulsd   %xmm7, %xmm1        # alpha
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lp1_k

    movsd   %xmm0, (%rsi, %rdx, 8)  # tmp[i][j]

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lp1_j

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lp1_i

    # ==================== Phase 2: D = beta * D + tmp * C ====================
    # Reload C and D
    movq    16(%rsp), %rax    # C -> rax
    movq    24(%rsp), %rbx    # D -> rbx

    xorq    %rdi, %rdi        # i = 0
.Lp2_i:
    # D_row = D + i * nl * 8
    movq    %rdi, %rcx
    imulq   %r15, %rcx
    leaq    (%rbx, %rcx, 8), %r8   # r8 = D_row

    # tmp_row = tmp + i * nj * 8
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx, 8), %rsi  # rsi = tmp_row

    xorq    %rdx, %rdx        # j = 0 (over nl)
.Lp2_j:
    movsd   (%r8, %rdx, 8), %xmm0   # D[i][j]
    mulsd   %xmm6, %xmm0            # D[i][j] *= beta

    xorq    %rcx, %rcx        # k = 0 (over nj)
.Lp2_k:
    movsd   (%rsi, %rcx, 8), %xmm1  # tmp[i][k]
    movsd   (%rax, %rcx, %r15, 8), %xmm2  # C[k][j] = C + k * nl * 8 + j * 8
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lp2_k

    movsd   %xmm0, (%r8, %rdx, 8)  # D[i][j] = acc

    incq    %rdx
    cmpq    %r15, %rdx
    jl      .Lp2_j

    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lp2_i

    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
