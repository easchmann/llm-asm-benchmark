# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8   = tmp
#   r9   = A
#   stack: B, C, D  (8(%rsp) is... actually only 6 int args fit in regs: rdi,rsi,rdx,rcx,r8,r9)
#
# So B, C, D are on the stack:
#   8(%rsp)  = return address
#   16(%rsp) = B
#   24(%rsp) = C
#   32(%rsp) = D
#
# We'll save everything into callee-saved registers early.

    .text
    .globl mm2
    .type mm2, @function

mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp        # keep stack aligned (6 pushes = 48 bytes, +16 = 64, multiple of 16)

    # Load stack args (B, C, D) - need offset based on current rsp.
    # After prologue: pushed 6 regs (48 bytes) + sub 16 = 64 bytes moved.
    # Original return address was at rsp0. Now rsp = rsp0 - 64.
    # B was at rsp0+8, C at rsp0+16, D at rsp0+24.
    # So from current rsp: B at rsp+72, C at rsp+80, D at rsp+88.
    movq    72(%rsp), %r10    # B
    movq    80(%rsp), %r11    # C
    movq    88(%rsp), %r12   # D  -> but r12 is callee-saved and used, let's pick free regs carefully

    # Register plan:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # r8  = tmp
    # r9  = A
    # r10 = B
    # r11 = C
    # r12 = D
    # alpha in xmm0, beta in xmm1 -- need to preserve across loops; move to xmm8/xmm9 (not needed save, caller-saved but we control)
    # We'll use xmm8 = alpha (broadcast later), xmm9 = beta

    movq    88(%rsp), %r12    # D

    movsd   %xmm0, %xmm8      # alpha
    movsd   %xmm1, %xmm9      # beta

    # Save loop-invariant sizes into callee-saved regs:
    # r13 = i (outer loop counter)
    # r14, r15, rbx, rbp available for inner use

    # ---------- First loop: compute tmp = alpha * A * B ----------
    # for i in [0, ni):
    #   for j in [0, nj):
    #     tmp[i*nj+j] = 0
    #     for k in [0, nk):
    #       tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]

    xorq    %r13, %r13        # i = 0
.L_outer1:
    cmpq    %rdi, %r13
    jge     .L_done1

    movq    %r13, %rax
    imulq   %rdx, %rax        # rax = i*nk  (row offset in A)
    leaq    (%r9,%rax,8), %r14  # r14 = &A[i*nk]   (A row pointer)

    movq    %r13, %rax
    imulq   %rsi, %rax        # rax = i*nj  (row offset in tmp)
    leaq    (%r8,%rax,8), %r15  # r15 = &tmp[i*nj]  (tmp row pointer)

    xorq    %rbx, %rbx        # j = 0
.L_inner1_j:
    cmpq    %rsi, %rbx
    jge     .L_inner1_j_done

    xorpd   %xmm2, %xmm2      # sum = 0.0

    xorq    %rbp, %rbp        # k = 0
.L_inner1_k:
    cmpq    %rdx, %rbp
    jge     .L_inner1_k_done

    movsd   (%r14,%rbp,8), %xmm3      # A[i*nk+k]
    mulsd   %xmm8, %xmm3              # alpha * A[i*nk+k]

    # B[k*nj+j]  -> addr = B + (k*nj + j)*8
    movq    %rbp, %rax
    imulq   %rsi, %rax
    addq    %rbx, %rax
    movsd   (%r10,%rax,8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbp
    jmp     .L_inner1_k
.L_inner1_k_done:

    movsd   %xmm2, (%r15,%rbx,8)

    incq    %rbx
    jmp     .L_inner1_j
.L_inner1_j_done:

    incq    %r13
    jmp     .L_outer1
.L_done1:

    # ---------- Second loop: D = D*beta + tmp * C ----------
    # for i in [0, ni):
    #   for j in [0, nl):
    #     D[i*nl+j] *= beta
    #     for k in [0, nj):
    #       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]

    xorq    %r13, %r13        # i = 0
.L_outer2:
    cmpq    %rdi, %r13
    jge     .L_done2

    movq    %r13, %rax
    imulq   %rsi, %rax        # i*nj
    leaq    (%r8,%rax,8), %r14   # r14 = &tmp[i*nj]

    movq    %r13, %rax
    imulq   %rcx, %rax        # i*nl
    leaq    (%r12,%rax,8), %r15 # r15 = &D[i*nl]

    xorq    %rbx, %rbx        # j = 0
.L_inner2_j:
    cmpq    %rcx, %rbx
    jge     .L_inner2_j_done

    movsd   (%r15,%rbx,8), %xmm2   # D[i*nl+j]
    mulsd   %xmm9, %xmm2           # *= beta

    xorq    %rbp, %rbp        # k = 0
.L_inner2_k:
    cmpq    %rsi, %rbp
    jge     .L_inner2_k_done

    movsd   (%r14,%rbp,8), %xmm3   # tmp[i*nj+k]

    # C[k*nl+j] -> addr = C + (k*nl+j)*8
    movq    %rbp, %rax
    imulq   %rcx, %rax
    addq    %rbx, %rax
    movsd   (%r11,%rax,8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbp
    jmp     .L_inner2_k
.L_inner2_k_done:

    movsd   %xmm2, (%r15,%rbx,8)

    incq    %rbx
    jmp     .L_inner2_j
.L_inner2_j_done:

    incq    %r13
    jmp     .L_outer2
.L_done2:

    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size mm2, .-mm2
