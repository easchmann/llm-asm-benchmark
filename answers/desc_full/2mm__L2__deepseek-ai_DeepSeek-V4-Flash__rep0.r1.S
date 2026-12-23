    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#         double *tmp, const double *A, const double *B, const double *C, double *D)

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load extra pointers (B, C, D)
    movq    16(%rbp), %r10   # B
    movq    24(%rbp), %r11   # C
    movq    32(%rbp), %rbx   # D

    # Preserve sizes
    movq    %rdi, %r12       # ni
    movq    %rsi, %r13       # nj
    movq    %rdx, %r14       # nk
    movq    %rcx, %r15       # nl

    # ================== Compute tmp = alpha * A * B =====================
    xorl    %eax, %eax       # i = 0
.L_i_loop_tmp:
    cmpq    %r12, %rax
    jge     .L_tmp_done

    xorl    %ecx, %ecx       # j = 0
.L_j_loop_tmp:
    cmpq    %r13, %rcx
    jge     .L_i_next_tmp

    # address of tmp[i*nj + j]
    movq    %rax, %rdx
    imulq   %r13, %rdx       # i*nj
    addq    %rcx, %rdx       # +j
    leaq    (%r8,%rdx,8), %rdx   # &tmp[i*nj+j]

    # address of A[i*nk]
    movq    %rax, %rsi
    imulq   %r14, %rsi       # i*nk
    leaq    (%r9,%rsi,8), %rsi   # &A[i*nk]

    xorl    %edi, %edi       # k = 0
    vxorpd  %xmm2, %xmm2, %xmm2   # accumulator = 0.0
.L_k_loop_tmp:
    cmpq    %r14, %rdi
    jge     .L_store_tmp

    # load A[i*nk + k]
    movsd   (%rsi,%rdi,8), %xmm4
    # address of B[k*nj + j] = B + (k*nj + j)*8
    movq    %rdi, %rax
    imulq   %r13, %rax       # k*nj
    addq    %rcx, %rax       # +j
    movsd   (%r10,%rax,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm2   # xmm2 += xmm4*xmm5

    incq    %rdi
    jmp     .L_k_loop_tmp

.L_store_tmp:
    # multiply by alpha
    vmulsd  %xmm0, %xmm2, %xmm2
    movsd   %xmm2, (%rdx)

    incq    %rcx
    jmp     .L_j_loop_tmp

.L_i_next_tmp:
    incq    %rax
    jmp     .L_i_loop_tmp

.L_tmp_done:

    # ================== Compute D = tmp * C + beta * D ==================
    xorl    %eax, %eax       # i = 0
.L_i_loop_D:
    cmpq    %r12, %rax
    jge     .L_done

    xorl    %ecx, %ecx       # l = 0
.L_l_loop_D:
    cmpq    %r15, %rcx
    jge     .L_i_next_D

    # compute D[i*nl + l]
    movq    %rax, %rdx
    imulq   %r15, %rdx       # i*nl
    addq    %rcx, %rdx       # +l
    leaq    (%rbx,%rdx,8), %rdx   # &D[i*nl+l]

    # start with beta * D[i*nl+l]
    movsd   (%rdx), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6

    # tmp[i*nj] start
    movq    %rax, %rsi
    imulq   %r13, %rsi       # i*nj
    leaq    (%r8,%rsi,8), %rsi   # &tmp[i*nj]

    xorl    %edi, %edi       # p = 0
.L_p_loop_D:
    cmpq    %r13, %rdi
    jge     .L_store_D

    # load tmp[i*nj+p]
    movsd   (%rsi,%rdi,8), %xmm7
    # load C[p*nl + l]
    movq    %rdi, %rax
    imulq   %r15, %rax       # p*nl
    addq    %rcx, %rax       # +l
    movsd   (%r11,%rax,8), %xmm8

    vfmadd231sd %xmm7, %xmm8, %xmm6   # xmm6 += tmp*C

    incq    %rdi
    jmp     .L_p_loop_D

.L_store_D:
    movsd   %xmm6, (%rdx)

    incq    %rcx
    jmp     .L_l_loop_D

.L_i_next_D:
    incq    %rax
    jmp     .L_i_loop_D

.L_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm2, .-mm2
