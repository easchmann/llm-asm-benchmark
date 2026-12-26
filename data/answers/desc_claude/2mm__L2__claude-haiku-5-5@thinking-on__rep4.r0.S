    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $128, %rsp

    # Spill arguments to locals (rbp-relative)
    movq %rdi, -48(%rbp)     # ni
    movq %rsi, -56(%rbp)     # nj
    movq %rdx, -64(%rbp)     # nk
    movq %rcx, -72(%rbp)     # nl
    movq %r8,  -80(%rbp)     # tmp
    movq %r9,  -88(%rbp)     # A
    movq 16(%rbp), %rax
    movq %rax, -96(%rbp)     # B  (7th arg)
    movq 24(%rbp), %rax
    movq %rax, -104(%rbp)    # C  (8th arg)
    movq 32(%rbp), %rax
    movq %rax, -112(%rbp)    # D  (9th arg)
    movsd %xmm0, -120(%rbp)  # alpha
    movsd %xmm1, -128(%rbp)  # beta

    # ---------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ---------------------------------------------------------
    xorq %r12, %r12                  # i = 0
.Li1:
    cmpq -48(%rbp), %r12
    jge  .Li1e
    movq -56(%rbp), %rax             # nj
    imulq %r12, %rax
    movq -80(%rbp), %r14
    leaq (%r14,%rax,8), %r14         # r14 = &tmp[i][0]
    movq -64(%rbp), %rax             # nk
    imulq %r12, %rax
    movq -88(%rbp), %r11
    leaq (%r11,%rax,8), %r11         # r11 = &A[i][0]

    # zero tmp row i
    xorq %rbx, %rbx
    xorpd %xmm2, %xmm2
.Lz1:
    cmpq -56(%rbp), %rbx
    jge  .Lz1e
    movsd %xmm2, (%r14,%rbx,8)
    incq %rbx
    jmp  .Lz1
.Lz1e:

    xorq %r13, %r13                  # k = 0
.Lk1:
    cmpq -64(%rbp), %r13
    jge  .Lk1e
    movsd (%r11,%r13,8), %xmm3       # A[i][k]
    mulsd -120(%rbp), %xmm3          # * alpha
    unpcklpd %xmm3, %xmm3            # broadcast
    movq -56(%rbp), %rax             # nj
    imulq %r13, %rax
    movq -96(%rbp), %r10
    leaq (%r10,%rax,8), %r10         # r10 = &B[k][0]
    movq -56(%rbp), %r15             # n = nj
    xorq %rbx, %rbx
.Lav1:                               # tmp_row[j] += a * B_row[j]
    leaq 2(%rbx), %rax
    cmpq %r15, %rax
    jg   .Lavt1
    movupd (%r10,%rbx,8), %xmm4
    mulpd %xmm3, %xmm4
    movupd (%r14,%rbx,8), %xmm5
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r14,%rbx,8)
    addq $2, %rbx
    jmp  .Lav1
.Lavt1:
    cmpq %r15, %rbx
    jge  .Lav1e
    movsd (%r10,%rbx,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%r14,%rbx,8), %xmm4
    movsd %xmm4, (%r14,%rbx,8)
.Lav1e:
    incq %r13
    jmp  .Lk1
.Lk1e:
    incq %r12
    jmp  .Li1
.Li1e:

    # ---------------------------------------------------------
    # Phase 2a: D *= beta (flat, ni*nl elements)
    # ---------------------------------------------------------
    movq -48(%rbp), %r15
    imulq -72(%rbp), %r15            # count = ni*nl
    movq -112(%rbp), %r14            # D
    movsd -128(%rbp), %xmm3          # beta
    unpcklpd %xmm3, %xmm3
    xorq %rbx, %rbx
.Lsc:
    leaq 2(%rbx), %rax
    cmpq %r15, %rax
    jg   .Lsct
    movupd (%r14,%rbx,8), %xmm4
    mulpd %xmm3, %xmm4
    movupd %xmm4, (%r14,%rbx,8)
    addq $2, %rbx
    jmp  .Lsc
.Lsct:
    cmpq %r15, %rbx
    jge  .Lsce
    movsd (%r14,%rbx,8), %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, (%r14,%rbx,8)
.Lsce:

    # ---------------------------------------------------------
    # Phase 2b: D[i][l] += sum_j tmp[i][j] * C[j][l]
    # ---------------------------------------------------------
    xorq %r12, %r12                  # i = 0
.Li2:
    cmpq -48(%rbp), %r12
    jge  .Li2e
    movq -72(%rbp), %rax             # nl
    imulq %r12, %rax
    movq -112(%rbp), %r14
    leaq (%r14,%rax,8), %r14         # r14 = &D[i][0]
    movq -56(%rbp), %rax             # nj
    imulq %r12, %rax
    movq -80(%rbp), %r11
    leaq (%r11,%rax,8), %r11         # r11 = &tmp[i][0]

    xorq %r13, %r13                  # j = 0
.Lj2:
    cmpq -56(%rbp), %r13
    jge  .Lj2e
    movsd (%r11,%r13,8), %xmm3       # t = tmp[i][j]
    unpcklpd %xmm3, %xmm3
    movq -72(%rbp), %rax             # nl
    imulq %r13, %rax
    movq -104(%rbp), %r10
    leaq (%r10,%rax,8), %r10         # r10 = &C[j][0]
    movq -72(%rbp), %r15             # n = nl
    xorq %rbx, %rbx
.Lav2:                               # D_row[l] += t * C_row[l]
    leaq 2(%rbx), %rax
    cmpq %r15, %rax
    jg   .Lavt2
    movupd (%r10,%rbx,8), %xmm4
    mulpd %xmm3, %xmm4
    movupd (%r14,%rbx,8), %xmm5
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r14,%rbx,8)
    addq $2, %rbx
    jmp  .Lav2
.Lavt2:
    cmpq %r15, %rbx
    jge  .Lav2e
    movsd (%r10,%rbx,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%r14,%rbx,8), %xmm4
    movsd %xmm4, (%r14,%rbx,8)
.Lav2e:
    incq %r13
    jmp  .Lj2
.Lj2e:
    incq %r12
    jmp  .Li2
.Li2e:

    # ---------------------------------------------------------
    # Epilogue
    # ---------------------------------------------------------
    leaq -40(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
