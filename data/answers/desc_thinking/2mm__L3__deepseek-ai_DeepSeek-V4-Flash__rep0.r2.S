    .text
    .globl mm2
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D

    # Save alpha, beta on stack
    movsd   %xmm0, -8(%rbp)
    movsd   %xmm1, -16(%rbp)

    # Save B, C, D pointers on stack for easy access
    movq    16(%rbp), %r10
    movq    %r10, -24(%rbp)     # B pointer
    movq    24(%rbp), %r10
    movq    %r10, -32(%rbp)     # C pointer
    movq    32(%rbp), %r10
    movq    %r10, -40(%rbp)     # D pointer

    # ---------- 1) tmp = alpha * (A * B)  ----------
    # Zero tmp (size ni*nj)
    movq    %rdi, %r10          # r10 = ni
    imulq   %rsi, %r10          # r10 = ni*nj
    xorq    %r11, %r11
    xorpd   %xmm2, %xmm2
.zero_loop:
    cmpq    %r10, %r11
    jge     .zero_done
    movsd   %xmm2, (%r8,%r11,8)
    incq    %r11
    jmp     .zero_loop
.zero_done:

    # Compute A*B for each (i,j)
    xorq    %r12, %r12          # i = 0
.outer_i:
    cmpq    %rdi, %r12
    jge     .done_AB
    xorq    %r13, %r13          # j = 0
.mid_j:
    cmpq    %rsi, %r13
    jge     .next_i
    # dot product for (i,j)
    xorpd   %xmm3, %xmm3        # sum = 0
    xorq    %r14, %r14          # k = 0
.inner_k:
    cmpq    %rdx, %r14
    jge     .store_AB
    # A[i*nk + k]
    movq    %r12, %rax
    imulq   %rdx, %rax
    addq    %r14, %rax
    movsd   (%r9,%rax,8), %xmm4
    # B[k*nj + j]
    movq    -24(%rbp), %r15     # B pointer
    movq    %r14, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    movsd   (%r15,%rax,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    incq    %r14
    jmp     .inner_k
.store_AB:
    # tmp[i*nj + j] = alpha * sum
    mulsd   -8(%rbp), %xmm3
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    movsd   %xmm3, (%r8,%rax,8)
    incq    %r13
    jmp     .mid_j
.next_i:
    incq    %r12
    jmp     .outer_i
.done_AB:

    # ---------- 2) D = beta*D + tmp*C ----------
    # First scale D by beta
    movq    -40(%rbp), %r15     # D pointer
    xorq    %r12, %r12          # i = 0
.scale_D_i:
    cmpq    %rdi, %r12
    jge     .scale_D_done
    xorq    %r13, %r13          # j = 0
.scale_D_j:
    cmpq    %rcx, %r13
    jge     .scale_D_next_i
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r13, %rax
    movsd   (%r15,%rax,8), %xmm4
    mulsd   -16(%rbp), %xmm4
    movsd   %xmm4, (%r15,%rax,8)
    incq    %r13
    jmp     .scale_D_j
.scale_D_next_i:
    incq    %r12
    jmp     .scale_D_i
.scale_D_done:

    # Now add tmp*C
    movq    -32(%rbp), %r14     # C pointer
    xorq    %r12, %r12          # i = 0
.add_C_i:
    cmpq    %rdi, %r12
    jge     .done_all
    xorq    %r13, %r13          # j = 0 (over nl)
.add_C_j:
    cmpq    %rcx, %r13
    jge     .add_C_next_i
    xorpd   %xmm3, %xmm3
    xorq    %r11, %r11          # k = 0 (over nj)
.add_C_k:
    cmpq    %rsi, %r11
    jge     .add_stored
    # tmp[i*nj + k]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    movsd   (%r8,%rax,8), %xmm4
    # C[k*nl + j]
    movq    %r11, %rax
    imulq   %rcx, %rax
    addq    %r13, %rax
    movsd   (%r14,%rax,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    incq    %r11
    jmp     .add_C_k
.add_stored:
    # D[i*nl + j] += sum
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r13, %rax
    movsd   (%r15,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%rax,8)
    incq    %r13
    jmp     .add_C_j
.add_C_next_i:
    incq    %r12
    jmp     .add_C_i
.done_all:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
