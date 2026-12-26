# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * A(ni x nk) * B(nk x nj)        -> ni x nj
# D   = beta * D(ni x nl) + tmp(ni x nj) * C(nj x nl)

    .text
    .globl mm2
    .type mm2, @function

mm2:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $16, %rsp
    # rsp now = rsp_entry - 48(pushes) - 16(sub) = rsp_entry - 64
    # stack args relative to rsp_entry: B=8, C=16, D=24
    # => B at rsp+72, C at rsp+80, D at rsp+88

    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # nl

    movsd   %xmm0, 0(%rsp)   # alpha
    movsd   %xmm1, 8(%rsp)   # beta

    movq    72(%rsp), %r14  # B
    movq    80(%rsp), %r15  # C
    movq    88(%rsp), %rbp  # D

    movq    %r8, %rbx       # tmp
    movq    %r9, %rcx       # A

    # ---------------- Step 1: tmp = alpha * A * B ----------------
    xorq    %rax, %rax      # i = 0
.s1_i_loop:
    cmpq    %r10, %rax
    jge     .s1_i_done

    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%rbx,%r8,8), %r9     # tmp row i -> r9

    # zero tmp row
    xorq    %rdx, %rdx
.s1_zero_loop:
    cmpq    %r11, %rdx
    jge     .s1_zero_done
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r9,%rdx,8)
    incq    %rdx
    jmp     .s1_zero_loop
.s1_zero_done:

    movq    %rax, %r8
    imulq   %r12, %r8
    leaq    (%rcx,%r8,8), %r8     # A row i -> r8

    xorq    %rdx, %rdx            # k = 0
.s1_k_loop:
    cmpq    %r12, %rdx
    jge     .s1_i_next

    movsd   (%r8,%rdx,8), %xmm0   # A[i,k]
    movsd   0(%rsp), %xmm1        # alpha
    mulsd   %xmm1, %xmm0          # a = alpha*A[i,k]

    movq    %rdx, %rsi
    imulq   %r11, %rsi
    leaq    (%r14,%rsi,8), %rsi   # B row k -> rsi

    xorq    %rdi, %rdi            # j = 0
.s1_j_loop:
    cmpq    %r11, %rdi
    jge     .s1_k_next
    movsd   (%rsi,%rdi,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%r9,%rdi,8), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%r9,%rdi,8)
    incq    %rdi
    jmp     .s1_j_loop

.s1_k_next:
    incq    %rdx
    jmp     .s1_k_loop

.s1_i_next:
    incq    %rax
    jmp     .s1_i_loop
.s1_i_done:

    # ---------------- Step 2: D = beta*D + tmp*C ----------------
    xorq    %rax, %rax      # i = 0
.s2_i_loop:
    cmpq    %r10, %rax
    jge     .s2_i_done

    movq    %rax, %r8
    imulq   %r13, %r8
    leaq    (%rbp,%r8,8), %r9      # D row i -> r9

    movsd   8(%rsp), %xmm1         # beta

    xorq    %rdx, %rdx
.s2_scale_loop:
    cmpq    %r13, %rdx
    jge     .s2_scale_done
    movsd   (%r9,%rdx,8), %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, (%r9,%rdx,8)
    incq    %rdx
    jmp     .s2_scale_loop
.s2_scale_done:

    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%rbx,%r8,8), %r8      # tmp row i -> r8

    xorq    %rdx, %rdx             # j = 0
.s2_j_loop:
    cmpq    %r11, %rdx
    jge     .s2_i_next

    movsd   (%r8,%rdx,8), %xmm0    # t = tmp[i,j]

    movq    %rdx, %rsi
    imulq   %r13, %rsi
    leaq    (%r15,%rsi,8), %rsi    # C row j -> rsi

    xorq    %rdi, %rdi             # l = 0
.s2_l_loop:
    cmpq    %r13, %rdi
    jge     .s2_j_next
    movsd   (%rsi,%rdi,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%r9,%rdi,8), %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%r9,%rdi,8)
    incq    %rdi
    jmp     .s2_l_loop

.s2_j_next:
    incq    %rdx
    jmp     .s2_j_loop

.s2_i_next:
    incq    %rax
    jmp     .s2_i_loop
.s2_i_done:

    add     $16, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size mm2, .-mm2
