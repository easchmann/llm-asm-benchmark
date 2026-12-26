    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Arguments:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#   r8=tmp  r9=A    8(%rsp)=B  16(%rsp)=C  24(%rsp)=D   (at entry)
#
# Register allocation (callee-saved registers hold loop-invariant values):
#   rbx=ni  rbp=nj  r12=nk  r13=nl  r14=tmp  r15=A
#   rax=B   r10=C   r11=D

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx              # ni
    mov %rsi, %rbp              # nj
    mov %rdx, %r12              # nk
    mov %rcx, %r13              # nl
    mov %r8,  %r14              # tmp
    mov %r9,  %r15              # A
    mov 56(%rsp), %rax          # B  (8 + 48)
    mov 64(%rsp), %r10          # C  (16 + 48)
    mov 72(%rsp), %r11          # D  (24 + 48)

    # ------------------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ------------------------------------------------------------------
    xor %rdi, %rdi              # i = 0
.L1_i:
    cmp %rbx, %rdi
    jge .L1_done

    # rcx = &tmp[i][0]
    mov %rdi, %rcx
    imul %rbp, %rcx
    lea (%r14,%rcx,8), %rcx

    # zero tmp row
    pxor %xmm3, %xmm3
    xor %rdx, %rdx
.L1_zero:
    cmp %rbp, %rdx
    jge .L1_zero_done
    movsd %xmm3, (%rcx,%rdx,8)
    inc %rdx
    jmp .L1_zero
.L1_zero_done:

    # r9 = &A[i][0]
    mov %rdi, %r9
    imul %r12, %r9
    lea (%r15,%r9,8), %r9

    xor %rsi, %rsi              # k = 0
.L1_k:
    cmp %r12, %rsi
    jge .L1_k_done

    movsd (%r9,%rsi,8), %xmm2   # a = A[i][k]

    # r8 = &B[k][0]
    mov %rsi, %r8
    imul %rbp, %r8
    lea (%rax,%r8,8), %r8

    xor %rdx, %rdx              # j = 0
.L1_j:
    cmp %rbp, %rdx
    jge .L1_j_done
    movsd (%r8,%rdx,8), %xmm3   # B[k][j]
    mulsd %xmm2, %xmm3          # a * B[k][j]
    addsd (%rcx,%rdx,8), %xmm3  # + tmp[i][j]
    movsd %xmm3, (%rcx,%rdx,8)
    inc %rdx
    jmp .L1_j
.L1_j_done:

    inc %rsi
    jmp .L1_k
.L1_k_done:

    # tmp[i][j] *= alpha
    xor %rdx, %rdx
.L1_scale:
    cmp %rbp, %rdx
    jge .L1_scale_done
    movsd (%rcx,%rdx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%rcx,%rdx,8)
    inc %rdx
    jmp .L1_scale
.L1_scale_done:

    inc %rdi
    jmp .L1_i
.L1_done:

    # ------------------------------------------------------------------
    # Phase 2: D[i][l] = beta * D[i][l] + sum_k tmp[i][k] * C[k][l]
    # ------------------------------------------------------------------
    xor %rdi, %rdi              # i = 0
.L2_i:
    cmp %rbx, %rdi
    jge .L2_done

    # rcx = &D[i][0]
    mov %rdi, %rcx
    imul %r13, %rcx
    lea (%r11,%rcx,8), %rcx

    # r9 = &tmp[i][0]
    mov %rdi, %r9
    imul %rbp, %r9
    lea (%r14,%r9,8), %r9

    # D[i][l] *= beta
    xor %rdx, %rdx
.L2_scale:
    cmp %r13, %rdx
    jge .L2_scale_done
    movsd (%rcx,%rdx,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rdx,8)
    inc %rdx
    jmp .L2_scale
.L2_scale_done:

    xor %rsi, %rsi              # k = 0
.L2_k:
    cmp %rbp, %rsi
    jge .L2_k_done

    movsd (%r9,%rsi,8), %xmm4   # t = tmp[i][k]

    # r8 = &C[k][0]
    mov %rsi, %r8
    imul %r13, %r8
    lea (%r10,%r8,8), %r8

    xor %rdx, %rdx              # l = 0
.L2_l:
    cmp %r13, %rdx
    jge .L2_l_done
    movsd (%r8,%rdx,8), %xmm3   # C[k][l]
    mulsd %xmm4, %xmm3          # t * C[k][l]
    addsd (%rcx,%rdx,8), %xmm3  # + D[i][l]
    movsd %xmm3, (%rcx,%rdx,8)
    inc %rdx
    jmp .L2_l
.L2_l_done:

    inc %rsi
    jmp .L2_k
.L2_k_done:

    inc %rdi
    jmp .L2_i
.L2_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
