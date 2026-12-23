# mm2.s — x86-64 AT&T syntax
.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $80, %rsp         # 6 pushes + 80 = 112, which is multiple of 16

    # Save arguments into stack (including pointers)
    movq  %rdi, -8(%rbp)    # ni
    movq  %rsi, -16(%rbp)   # nj
    movq  %rdx, -24(%rbp)   # nk
    movq  %rcx, -32(%rbp)   # nl
    movsd %xmm0, -40(%rbp)  # alpha
    movsd %xmm1, -48(%rbp)  # beta

    # Save pointers from stack arguments
    movq  16(%rbp), %rax    # B
    movq  24(%rbp), %rdx    # C
    movq  32(%rbp), %rcx    # D
    movq  %r8, -56(%rbp)    # tmp
    movq  %r9, -64(%rbp)    # A
    movq  %rax, -72(%rbp)   # B
    movq  %rdx, -80(%rbp)   # C
    movq  %rcx, -88(%rbp)   # D

    # ---- First loop: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] ----
    xorq  %r10, %r10        # i = 0
.L1_outer:
    cmpq  -8(%rbp), %r10
    jge   .L1_done
    xorq  %r11, %r11        # j = 0
.L1_inner:
    cmpq  -16(%rbp), %r11
    jge   .L1_next_i

    # dot product
    xorq  %rax, %rax        # k = 0
    xorpd %xmm2, %xmm2      # sum = 0.0
.L1_kloop:
    cmpq  -24(%rbp), %rax
    jge   .L1_kdone

    # A[i][k] : index = i*nk + k
    movq  %r10, %rdi
    imulq -24(%rbp), %rdi
    addq  %rax, %rdi
    movq  -64(%rbp), %r8
    movsd (%r8,%rdi,8), %xmm3

    # B[k][j] : index = k*nj + j
    movq  %rax, %rsi
    imulq -16(%rbp), %rsi
    addq  %r11, %rsi
    movq  -72(%rbp), %r9
    movsd (%r9,%rsi,8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq  %rax
    jmp   .L1_kloop

.L1_kdone:
    mulsd -40(%rbp), %xmm2
    # store to tmp[i][j]
    movq  %r10, %rax
    imulq -16(%rbp), %rax
    addq  %r11, %rax
    movq  -56(%rbp), %rdi
    movsd %xmm2, (%rdi,%rax,8)

    incq  %r11
    jmp   .L1_inner
.L1_next_i:
    incq  %r10
    jmp   .L1_outer
.L1_done:

    # ---- Second loop: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j] ----
    xorq  %r10, %r10        # i = 0
.L2_outer:
    cmpq  -8(%rbp), %r10
    jge   .L2_done
    xorq  %r11, %r11        # j = 0
.L2_inner:
    cmpq  -32(%rbp), %r11
    jge   .L2_next_i

    xorq  %rax, %rax        # k = 0
    xorpd %xmm2, %xmm2      # sum = 0.0
.L2_kloop:
    cmpq  -16(%rbp), %rax
    jge   .L2_kdone

    # tmp[i][k] : index = i*nj + k
    movq  %r10, %rdi
    imulq -16(%rbp), %rdi
    addq  %rax, %rdi
    movq  -56(%rbp), %r8
    movsd (%r8,%rdi,8), %xmm3

    # C[k][j] : index = k*nl + j
    movq  %rax, %rsi
    imulq -32(%rbp), %rsi
    addq  %r11, %rsi
    movq  -80(%rbp), %r9
    movsd (%r9,%rsi,8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq  %rax
    jmp   .L2_kloop

.L2_kdone:
    # D[i][j] = beta * D[i][j] + sum
    movq  %r10, %rax
    imulq -32(%rbp), %rax
    addq  %r11, %rax
    movq  -88(%rbp), %r8
    movsd (%r8,%rax,8), %xmm3
    mulsd -48(%rbp), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8,%rax,8)

    incq  %r11
    jmp   .L2_inner
.L2_next_i:
    incq  %r10
    jmp   .L2_outer
.L2_done:

    # ---- Epilogue ----
    addq  $80, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
