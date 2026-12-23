# mm2: D = beta*D + alpha*(A*B)*C   using tmp as scratch for alpha*A*B
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# SysV AMD64 argument mapping at entry:
#   rdi = ni   rsi = nj   rdx = nk   rcx = nl
#   r8  = tmp  r9  = A
#   xmm0 = alpha   xmm1 = beta
#   stack: [rsp+8]=B  [rsp+16]=C  [rsp+24]=D   ([rsp]=return addr)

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
    # 48 bytes pushed; original stack args now at:
    #   B at rsp+56, C at rsp+64, D at rsp+72

    mov  %r8,  %rbx        # rbx = tmp
    mov  %r9,  %rbp        # rbp = A
    mov  %rdi, %r12        # r12 = ni
    mov  %rsi, %r13        # r13 = nj
    mov  %rdx, %r14        # r14 = nk
    mov  %rcx, %r15        # r15 = nl

    mov  56(%rsp), %r8     # r8  = B
    mov  64(%rsp), %r9     # r9  = C
    mov  72(%rsp), %r10    # r10 = D

    movsd %xmm0, %xmm14    # xmm14 = alpha
    movsd %xmm1, %xmm15    # xmm15 = beta

    #############################################################
    # Loop 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    #############################################################
    xor   %rsi, %rsi              # i = 0
.L_outer1:
    cmp   %r12, %rsi
    jge   .L_outer1_end

    mov   %rsi, %rax
    imul  %r14, %rax              # rax = i*nk
    lea   (%rbp,%rax,8), %r11     # r11 = rowA = A + i*nk*8

    mov   %rsi, %rax
    imul  %r13, %rax              # rax = i*nj
    lea   (%rbx,%rax,8), %rdx     # rdx = rowTmp = tmp + i*nj*8

    xor   %rdi, %rdi              # j = 0
.L_inner1:
    cmp   %r13, %rdi
    jge   .L_inner1_end

    xorpd %xmm0, %xmm0            # sum = 0

    mov   %r8, %rax
    lea   (%rax,%rdi,8), %rax     # Bcol = B + j*8

    xor   %rcx, %rcx              # k = 0
.L_kloop1:
    cmp   %r14, %rcx
    jge   .L_kloop1_end
    movsd (%r11,%rcx,8), %xmm1    # A[i][k]
    movsd (%rax), %xmm2           # B[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea   (%rax,%r13,8), %rax     # advance Bcol by nj*8 (next row of B)
    inc   %rcx
    jmp   .L_kloop1
.L_kloop1_end:
    mulsd %xmm14, %xmm0           # sum *= alpha
    movsd %xmm0, (%rdx,%rdi,8)    # tmp[i][j] = sum

    inc   %rdi
    jmp   .L_inner1
.L_inner1_end:
    inc   %rsi
    jmp   .L_outer1
.L_outer1_end:

    #############################################################
    # Loop 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
    #############################################################
    xor   %rsi, %rsi              # i = 0
.L_outer2:
    cmp   %r12, %rsi
    jge   .L_outer2_end

    mov   %rsi, %rax
    imul  %r13, %rax              # rax = i*nj
    lea   (%rbx,%rax,8), %r11     # r11 = rowTmp = tmp + i*nj*8

    mov   %rsi, %rax
    imul  %r15, %rax              # rax = i*nl
    lea   (%r10,%rax,8), %rdx     # rdx = rowD = D + i*nl*8

    xor   %rdi, %rdi              # l = 0
.L_inner2:
    cmp   %r15, %rdi
    jge   .L_inner2_end

    xorpd %xmm0, %xmm0            # sum = 0

    mov   %r9, %rax
    lea   (%rax,%rdi,8), %rax     # Ccol = C + l*8

    xor   %rcx, %rcx              # j = 0
.L_kloop2:
    cmp   %r13, %rcx
    jge   .L_kloop2_end
    movsd (%r11,%rcx,8), %xmm1    # tmp[i][j]
    movsd (%rax), %xmm2           # C[j][l]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    lea   (%rax,%r15,8), %rax     # advance Ccol by nl*8 (next row of C)
    inc   %rcx
    jmp   .L_kloop2
.L_kloop2_end:
    movsd (%rdx,%rdi,8), %xmm3    # D[i][l]
    mulsd %xmm15, %xmm3           # beta * D[i][l]
    addsd %xmm3, %xmm0            # sum + beta*D[i][l]
    movsd %xmm0, (%rdx,%rdi,8)    # store result

    inc   %rdi
    jmp   .L_inner2
.L_inner2_end:
    inc   %rsi
    jmp   .L_outer2
.L_outer2_end:

    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret
    .size mm2, .-mm2
