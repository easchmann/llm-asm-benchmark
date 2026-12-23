.globl mm3
.text

# void mm3(
#   long ni,        // rdi
#   long nj,        // rsi
#   long nk,        // rdx
#   long nl,        // rcx
#   long nm,        // r8
#   double *E,      // r9
#   const double *A,// stack +8
#   const double *B,// stack +16
#   double *F,      // stack +24
#   const double *C,// stack +32
#   const double *D,// stack +40
#   double *G       // stack +48
# )

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $80, %rsp

    movq %rdi, -72(%rbp)   # ni
    movq %rsi, -80(%rbp)   # nj
    movq %rdx, -88(%rbp)   # nk
    movq %rcx, -96(%rbp)   # nl
    movq %r8,  -104(%rbp)  # nm

    movq 16(%rbp), %rax    # A
    movq %rax, -64(%rbp)
    movq 24(%rbp), %rax    # B
    movq %rax, -56(%rbp)
    movq 40(%rbp), %rax    # C
    movq %rax, -48(%rbp)
    movq 48(%rbp), %rax    # D
    movq %rax, -40(%rbp)
    movq 56(%rbp), %rax    # G
    movq %rax, -32(%rbp)

    # ---- Compute E (ni x nj): E = A * B ----
    movq -72(%rbp), %r12   # i loop (ni)
    xorq %r13, %r13
.L_loop_i_E:
    cmpq $0, %r12
    je .L_done_E
    movq -80(%rbp), %r14   # j loop (nj)
    xorq %r15, %r15
.L_loop_j_E:
    cmpq $0, %r14
    je .L_next_i_E

    # E[i*nj + j] = sum over k
    movq -72(%rbp), %rax
    imulq -80(%rbp), %rax
    addq %r15, %rax
    leaq (%r9,%rax,8), %rbx  # addr of E[i][j]

    vxorpd %ymm0, %ymm0, %ymm0
    movq -88(%rbp), %rcx    # nk
    xorq %rdx, %rdx
.L_loop_k_E:
    cmpq $0, %rcx
    je .L_store_E
    # A[i*nk + k]
    movq -72(%rbp), %rax
    imulq -88(%rbp), %rax
    addq %rdx, %rax
    movq -64(%rbp), %r8
    vmovsd (%r8,%rax,8), %xmm1
    # B[k*nj + j]
    movq -88(%rbp), %rax
    imulq -80(%rbp), %rax
    addq %r15, %rax
    movq -56(%rbp), %r8
    vmovsd (%r8,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jmp .L_loop_k_E
.L_store_E:
    vmovsd %xmm0, (%rbx)

    incq %r15
    decq %r14
    jmp .L_loop_j_E
.L_next_i_E:
    incq %r13
    decq %r12
    jmp .L_loop_i_E
.L_done_E:

    # ---- Compute F (nj x nl): F = C * D ----
    movq -80(%rbp), %r12   # i loop (nj)
    xorq %r13, %r13
.L_loop_i_F:
    cmpq $0, %r12
    je .L_done_F
    movq -96(%rbp), %r14   # j loop (nl)
    xorq %r15, %r15
.L_loop_j_F:
    cmpq $0, %r14
    je .L_next_i_F

    # F[i*nl + j] = sum over k
    movq -80(%rbp), %rax
    imulq -96(%rbp), %rax
    addq %r15, %rax
    movq 32(%rbp), %rbx    # F
    leaq (%rbx,%rax,8), %rbx

    vxorpd %ymm0, %ymm0, %ymm0
    movq -104(%rbp), %rcx  # nm
    xorq %rdx, %rdx
.L_loop_k_F:
    cmpq $0, %rcx
    je .L_store_F
    # C[i*nm + k]
    movq -80(%rbp), %rax
    imulq -104(%rbp), %rax
    addq %rdx, %rax
    movq -48(%rbp), %r8
    vmovsd (%r8,%rax,8), %xmm1
    # D[k*nl + j]
    movq -104(%rbp), %rax
    imulq -96(%rbp), %rax
    addq %r15, %rax
    movq -40(%rbp), %r8
    vmovsd (%r8,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jmp .L_loop_k_F
.L_store_F:
    vmovsd %xmm0, (%rbx)

    incq %r15
    decq %r14
    jmp .L_loop_j_F
.L_next_i_F:
    incq %r13
    decq %r12
    jmp .L_loop_i_F
.L_done_F:

    # ---- Compute G (ni x nl): G = E * F ----
    movq -72(%rbp), %r12   # i loop (ni)
    xorq %r13, %r13
.L_loop_i_G:
    cmpq $0, %r12
    je .L_done_G
    movq -96(%rbp), %r14   # j loop (nl)
    xorq %r15, %r15
.L_loop_j_G:
    cmpq $0, %r14
    je .L_next_i_G

    # G[i*nl + j] = sum over k
    movq -72(%rbp), %rax
    imulq -96(%rbp), %rax
    addq %r15, %rax
    movq -32(%rbp), %rbx
    leaq (%rbx,%rax,8), %rbx

    vxorpd %ymm0, %ymm0, %ymm0
    movq -80(%rbp), %rcx   # nj
    xorq %rdx, %rdx
.L_loop_k_G:
    cmpq $0, %rcx
    je .L_store_G
    # E[i*nj + k]
    movq -72(%rbp), %rax
    imulq -80(%rbp), %rax
    addq %rdx, %rax
    leaq (%r9,%rax,8), %r8
    vmovsd (%r8), %xmm1
    # F[k*nl + j]
    movq -80(%rbp), %rax
    imulq -96(%rbp), %rax
    addq %r15, %rax
    movq 32(%rbp), %r8
    vmovsd (%r8,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jmp .L_loop_k_G
.L_store_G:
    vmovsd %xmm0, (%rbx)

    incq %r15
    decq %r14
    jmp .L_loop_j_G
.L_next_i_G:
    incq %r13
    decq %r12
    jmp .L_loop_i_G
.L_done_G:

    addq $80, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
