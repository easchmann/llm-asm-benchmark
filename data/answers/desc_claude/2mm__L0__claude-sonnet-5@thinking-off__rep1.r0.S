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
#   r8  = tmp
#   r9  = A
#   stack: B, C, D  (8(%rbp), 16(%rbp), 24(%rbp)  after push rbp)

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r9        # save A (will restore via named reg later)
    sub     $16, %rsp  # keep stack 16-byte aligned (6 pushes so far -> even; +1 push +sub16 = fine)

    # Save scalar args into stable registers
    # ni -> r12, nj -> r13, nk -> r14, nl -> r15
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15

    # A pointer is saved on stack (pushed above), pop it to r9 again (unchanged)
    pop     %r9        # restore A into r9 (undo the push; but keep alignment)
    sub     $8, %rsp   # restore alignment padding lost by popping

    # At this point stack layout for original args B,C,D:
    # original call stack (before our pushes) had:
    #   8(%rbp)  = B
    #   16(%rbp) = C
    #   24(%rbp) = D
    mov     8(%rbp), %rbx    # B
    mov     16(%rbp), %r10   # C
    mov     24(%rbp), %r11   # D

    # Save alpha, beta in xmm registers that survive (xmm0, xmm1 keep their values,
    # we won't call anything else, so they're safe as-is)
    # We'll keep alpha in xmm0, beta in xmm1 throughout.

    # tmp pointer is in r8 (arg), keep it there.

    # ---------- First loop nest: compute tmp = alpha * A * B ----------
    # for i in 0..ni-1
    #   for j in 0..nj-1
    #     tmp[i*nj+j] = 0
    #     for k in 0..nk-1
    #       tmp[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]

    xor     %rax, %rax        # i = 0
.L_i1:
    cmp     %r12, %rax
    jge     .L_i1_done

    xor     %rcx, %rcx        # j = 0
.L_j1:
    cmp     %r13, %rcx
    jge     .L_j1_done

    vxorpd  %xmm2, %xmm2, %xmm2   # acc = 0.0

    xor     %rdx, %rdx        # k = 0
.L_k1:
    cmp     %r14, %rdx
    jge     .L_k1_done

    # A[i*nk + k]
    mov     %rax, %r8d        # dummy, we need real tmp register; use r9 computations carefully
    # compute addr of A[i*nk+k] using r9 (A base), %rax=i, %r14=nk, %rdx=k
    mov     %rax, %rsi        # rsi = i (temp, nj saved earlier in r13 is fine, we reuse rsi carefully)
    imul    %r14, %rsi        # rsi = i*nk
    add     %rdx, %rsi        # rsi = i*nk+k
    vmovsd  (%r9,%rsi,8), %xmm3    # A[i*nk+k]

    # B[k*nj + j]
    mov     %rdx, %rsi        # rsi = k
    imul    %r13, %rsi        # rsi = k*nj
    add     %rcx, %rsi        # rsi = k*nj+j
    vmovsd  (%rbx,%rsi,8), %xmm4   # B[k*nj+j]

    vmulsd  %xmm3, %xmm4, %xmm4    # A*B
    vmulsd  %xmm0, %xmm4, %xmm4    # alpha*A*B
    vaddsd  %xmm4, %xmm2, %xmm2    # acc += ...

    inc     %rdx
    jmp     .L_k1
.L_k1_done:

    # store tmp[i*nj+j] = acc
    mov     %rax, %rsi
    imul    %r13, %rsi
    add     %rcx, %rsi
    vmovsd  %xmm2, (%r8,%rsi,8)

    inc     %rcx
    jmp     .L_j1
.L_j1_done:

    inc     %rax
    jmp     .L_i1
.L_i1_done:

    # ---------- Second loop nest: D = beta*D + tmp * C ----------
    # for i in 0..ni-1
    #   for j in 0..nl-1
    #     D[i*nl+j] *= beta
    #     for k in 0..nj-1
    #       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]

    xor     %rax, %rax        # i = 0
.L_i2:
    cmp     %r12, %rax
    jge     .L_i2_done

    xor     %rcx, %rcx        # j = 0
.L_j2:
    cmp     %r15, %rcx
    jge     .L_j2_done

    # addr D[i*nl+j]
    mov     %rax, %rsi
    imul    %r15, %rsi
    add     %rcx, %rsi
    vmovsd  (%r11,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2    # D *= beta

    xor     %rdx, %rdx        # k = 0
.L_k2:
    cmp     %r13, %rdx
    jge     .L_k2_done

    # tmp[i*nj+k]
    mov     %rax, %rdi
    imul    %r13, %rdi
    add     %rdx, %rdi
    vmovsd  (%r8,%rdi,8), %xmm3

    # C[k*nl+j]
    mov     %rdx, %rdi
    imul    %r15, %rdi
    add     %rcx, %rdi
    vmovsd  (%r10,%rdi,8), %xmm4

    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    inc     %rdx
    jmp     .L_k2
.L_k2_done:

    mov     %rax, %rsi
    imul    %r15, %rsi
    add     %rcx, %rsi
    vmovsd  %xmm2, (%r11,%rsi,8)

    inc     %rcx
    jmp     .L_j2
.L_j2_done:

    inc     %rax
    jmp     .L_i2
.L_i2_done:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret
    .size mm2, .-mm2
