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
#   stack (before call, at entry): 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D (return addr at 0(%rsp))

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
    # 5 pushes of 8 bytes each = 40 bytes, plus push rbp (8) = 48 bytes total pushed
    # after "push rbp; mov rsp,rbp", stack args are at:
    #   16(%rbp) = B
    #   24(%rbp) = C
    #   32(%rbp) = D
    # (return address at 8(%rbp), saved rbp at 0(%rbp))

    mov     %rdi, %r12       # ni
    mov     %rsi, %r13       # nj
    mov     %rdx, %r14       # nk
    mov     %rcx, %r15       # nl

    mov     16(%rbp), %rbx   # B
    mov     24(%rbp), %r10   # C
    mov     32(%rbp), %r11   # D

    mov     %r9, %rdi        # A
    # r8 already holds tmp

    # alpha stays in xmm0, beta stays in xmm1 throughout (no calls made)

    # ---------- First loop nest: compute tmp = alpha * A * B ----------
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
    mov     %rax, %rsi        # rsi = i
    imul    %r14, %rsi        # rsi = i*nk
    add     %rdx, %rsi        # rsi = i*nk+k
    vmovsd  (%rdi,%rsi,8), %xmm3    # A[i*nk+k]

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
    mov     %rax, %r9
    imul    %r13, %r9
    add     %rdx, %r9
    vmovsd  (%r8,%r9,8), %xmm3

    # C[k*nl+j]
    mov     %rdx, %r9
    imul    %r15, %r9
    add     %rcx, %r9
    vmovsd  (%r10,%r9,8), %xmm4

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

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret
    .size mm2, .-mm2
