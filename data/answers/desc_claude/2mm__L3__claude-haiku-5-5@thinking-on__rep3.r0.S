# mm2: D = beta*D + alpha*(A*B)*C
# GNU as, AT&T syntax, x86-64 SysV.
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register use:
#   rdi=ni, rsi=nj, rdx=nk (later D), rcx=nl
#   xmm0=alpha, xmm1=beta
#   r8=tmp, r9=A, r10=B, r11=C
#   Stack args (after 6 pushes): B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov 56(%rsp), %r10              # B
    mov 64(%rsp), %r11              # C

    # ---- Step 1: tmp[0 .. ni*nj) = 0 ----
    mov %rdi, %r14
    imul %rsi, %r14                 # r14 = ni*nj
    xor %r15, %r15
    pxor %xmm2, %xmm2
.Lzero_loop:
    cmp %r14, %r15
    jge .Lzero_done
    movsd %xmm2, (%r8,%r15,8)
    inc %r15
    jmp .Lzero_loop
.Lzero_done:

    # ---- Step 2: tmp[i][j] += (alpha*A[i][k]) * B[k][j] ----
    xor %rbx, %rbx                  # i = 0
.Li_loop1:
    cmp %rdi, %rbx
    jge .Li_done1
    xor %r12, %r12                  # k = 0
.Lk_loop:
    cmp %rdx, %r12
    jge .Lk_done
    # r13 = i*nk + k ; xmm2 = alpha * A[i][k]
    mov %rbx, %r13
    imul %rdx, %r13
    add %r12, %r13
    movsd (%r9,%r13,8), %xmm2
    mulsd %xmm0, %xmm2
    # r14 = k*nj (B row offset), r15 = i*nj (tmp row offset)
    mov %r12, %r14
    imul %rsi, %r14
    mov %rbx, %r15
    imul %rsi, %r15
    xor %rbp, %rbp                  # j = 0
.Lj_loop1:
    cmp %rsi, %rbp
    jge .Lj_done1
    lea (%r14,%rbp), %rax           # index of B[k][j]
    movsd (%r10,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    lea (%r15,%rbp), %rax           # index of tmp[i][j]
    movsd (%r8,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rax,8)
    inc %rbp
    jmp .Lj_loop1
.Lj_done1:
    inc %r12
    jmp .Lk_loop
.Lk_done:
    inc %rbx
    jmp .Li_loop1
.Li_done1:

    # ---- Step 3: D[0 .. ni*nl) *= beta ----
    mov 72(%rsp), %rdx              # D
    mov %rdi, %r13
    imul %rcx, %r13                 # r13 = ni*nl
    xor %r12, %r12
.Lbeta_loop:
    cmp %r13, %r12
    jge .Lbeta_done
    movsd (%rdx,%r12,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%r12,8)
    inc %r12
    jmp .Lbeta_loop
.Lbeta_done:

    # ---- Step 4: D[i][l] += tmp[i][j] * C[j][l] ----
    xor %rbx, %rbx                  # i = 0
.Li_loop2:
    cmp %rdi, %rbx
    jge .Li_done2
    xor %rbp, %rbp                  # j = 0
.Lj_loop2:
    cmp %rsi, %rbp
    jge .Lj_done2
    # xmm2 = tmp[i][j]
    mov %rbx, %r15
    imul %rsi, %r15
    add %rbp, %r15
    movsd (%r8,%r15,8), %xmm2
    # r13 = i*nl (D row offset), r14 = j*nl (C row offset)
    mov %rbx, %r13
    imul %rcx, %r13
    mov %rbp, %r14
    imul %rcx, %r14
    xor %r12, %r12                  # l = 0
.Ll_loop:
    cmp %rcx, %r12
    jge .Ll_done
    lea (%r14,%r12), %rax           # index of C[j][l]
    movsd (%r11,%rax,8), %xmm3
    mulsd %xmm2, %xmm3
    lea (%r13,%r12), %rax           # index of D[i][l]
    movsd (%rdx,%rax,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdx,%rax,8)
    inc %r12
    jmp .Ll_loop
.Ll_done:
    inc %rbp
    jmp .Lj_loop2
.Lj_done2:
    inc %rbx
    jmp .Li_loop2
.Li_done2:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
