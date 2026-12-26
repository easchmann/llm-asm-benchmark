.globl mm3
.text

# void mm3(
#   long ni,      // rdi
#   long nj,      // rsi
#   long nk,      // rdx
#   long nl,      // rcx
#   long nm,      // r8
#   double *E,    // r9
#   const double *A,   // 8(%rsp)
#   const double *B,   // 16(%rsp)
#   double *F,    // 24(%rsp)
#   const double *C,   // 32(%rsp)
#   const double *D,   // 40(%rsp)
#   double *G     // 48(%rsp)
# )

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp                     # align stack

    # Save arguments
    movq  %rdi, %r12                   # ni
    movq  %rsi, %r13                   # nj
    movq  %rdx, %r14                   # nk
    movq  %rcx, %r15                   # nl
    movq  %r8,  %rbx                   # nm
    movq  %r9,  %r10                   # E (will use r10 as E pointer)

    movq  16(%rbp), %r11               # A
    movq  24(%rbp), %rax               # B
    movq  32(%rbp), %rcx               # F
    movq  40(%rbp), %rdx               # C
    movq  48(%rbp), %rsi               # D
    movq  56(%rbp), %rdi               # G

    # Save some pointers in callee-saved regs
    pushq %rax                          # B
    pushq %rcx                          # F
    pushq %rdx                          # C
    pushq %rsi                          # D
    pushq %rdi                          # G

    # -------------------------------------------------
    # 1) E = A * B   (ni x nj)
    # -------------------------------------------------
    movq  %r12, %r8                    # i loop
    xorl  %r9d, %r9d                   # i = 0
.L1_i:
    movq  %r13, %r10                   # nj
    xorl  %r11d, %r11d                 # j = 0
.L1_j:
    # E[i*nj + j] = 0.0
    movq  %r9, %rax
    imulq %r13, %rax
    addq  %r11, %rax
    leaq  (%r10,%rax,8), %rax          # E + (i*nj+j)*8
    movsd %xmm0, (%r10,%rax)           # zero (use any zero register)
    vxorpd %ymm0, %ymm0, %ymm0        # zero vector
    movq  %r9, %rcx                   # k = 0
    xorl  %ecx, %ecx
.L1_k:
    # sum += A[i*nk + k] * B[k*nj + j]
    movq  %r9, %rax
    imulq %r14, %rax
    addq  %rcx, %rax
    leaq  (%r11,%rax,8), %rax         # A + (i*nk+k)*8
    movsd (%r11,%rax), %xmm1
    movq  %rcx, %rdx
    imulq %r13, %rdx
    addq  %r11, %rdx
    leaq  (%r10,%rdx,8), %rdx         # B + (k*nj+j)*8
    movsd (%r10,%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %r14, %rcx
    jl    .L1_k

    movq  %r9, %rax
    imulq %r13, %rax
    addq  %r11, %rax
    leaq  (%r10,%rax,8), %rax
    movsd %xmm0, (%r10,%rax)

    incq  %r11
    cmpq  %r13, %r11
    jl    .L1_j

    incq  %r9
    cmpq  %r12, %r9
    jl    .L1_i

    # -------------------------------------------------
    # 2) F = C * D   (nj x nl)
    # -------------------------------------------------
    movq  %r13, %r8                    # i
    xorl  %r9d, %r9d
.L2_i:
    movq  %r15, %r10                   # nl
    xorl  %r11d, %r11d
.L2_j:
    # F[i*nl + j] = 0.0
    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (%r10,%rax,8), %rax
    vxorpd %ymm0, %ymm0, %ymm0
    movq  %rbx, %rcx                   # nm
    xorl  %ecx, %ecx
.L2_k:
    # sum += C[i*nm + k] * D[k*nl + j]
    movq  %r9, %rax
    imulq %rbx, %rax
    addq  %rcx, %rax
    leaq  (%rdx,%rax,8), %rax          # C + (i*nm+k)*8
    movsd (%rdx,%rax), %xmm1
    movq  %rcx, %rsi
    imulq %r15, %rsi
    addq  %r11, %rsi
    leaq  (%rsi,%rsi,8), %rsi         # just multiply by 8
    shlq  $3, %rsi
    movsd (%rsi,%r14), %xmm2           # D + (k*nl+j)*8
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %rbx, %rcx
    jl    .L2_k

    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (%r10,%rax,8), %rax
    movsd %xmm0, (%r10,%rax)

    incq  %r11
    cmpq  %r15, %r11
    jl    .L2_j

    incq  %r9
    cmpq  %r13, %r9
    jl    .L2_i

    # -------------------------------------------------
    # 3) G = E * F   (ni x nl)
    # -------------------------------------------------
    popq  %rdi                         # G
    popq  %rsi                         # D
    popq  %rdx                         # C
    popq  %rcx                         # F
    popq  %rax                         # B

    movq  %r12, %r8
    xorl  %r9d, %r9d
.L3_i:
    movq  %r15, %r10
    xorl  %r11d, %r11d
.L3_j:
    # G[i*nl + j] = 0.0
    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (%rdi,%rax,8), %rax
    vxorpd %ymm0, %ymm0, %ymm0
    xorl  %ecx, %ecx                  # k
.L3_k:
    # sum += E[i*nj + k] * F[k*nl + j]
    movq  %r9, %rsi
    imulq %r13, %rsi
    addq  %rcx, %rsi
    leaq  (%r10,%rsi,8), %rsi         # E + (i*nj+k)*8
    movsd (%r10,%rsi), %xmm1
    movq  %rcx, %rdx
    imulq %r15, %rdx
    addq  %r11, %rdx
    leaq  (%rcx,%rdx,8), %rdx
    movsd (%rcx,%rdx), %xmm2          # F + (k*nl+j)*8
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    cmpq  %r13, %rcx
    jl    .L3_k

    movq  %r9, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (%rdi,%rax,8), %rax
    movsd %xmm0, (%rdi,%rax)

    incq  %r11
    cmpq  %r15, %r11
    jl    .L3_j

    incq  %r9
    cmpq  %r12, %r9
    jl    .L3_i

    # Restore and return
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm3, .-mm3
