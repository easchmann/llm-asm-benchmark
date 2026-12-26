.text
.global gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 ABI register mapping:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

gesummv:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers we will clobber.
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Register assignment (after prologue):
    #   rbx  = n
    #   r12  = A  (base pointer, constant)
    #   r13  = B  (base pointer, constant)
    #   r14  = tmp
    #   r15  = x  (base pointer, constant)
    #   rbp  = y
    #   xmm6 = alpha (broadcast)
    #   xmm7 = beta  (broadcast)
    # ------------------------------------------------------------
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # B
    movq    %rcx, %r14        # tmp
    movq    %r8,  %r15        # x
    movq    %r9,  %rbp        # y

    vmovsd  %xmm0, %xmm6      # alpha -> xmm6
    vmovsd  %xmm1, %xmm7      # beta  -> xmm7
    vbroadcastsd %xmm6, %ymm6 # ymm6 = [alpha,alpha,alpha,alpha]
    vbroadcastsd %xmm7, %ymm7 # ymm7 = [beta, beta, beta, beta]

    # ============================================================
    # Phase 1: tmp = A * x    (tmp is scratch, ymm registers free)
    # ============================================================
    xorl    %eax, %eax        # row index i = 0
    testq   %rbx, %rbx
    jle     .Lmatvec_done     # n == 0 guard (not needed per spec, but safe)

.Lmatvec_outer:
    # rdi = pointer to A[i* n]
    leaq    (%r12,%rax,8), %rdi       # A + i*n*sizeof(double)
    xorl    %edx, %edx                # column index j = 0
    vxorpd  %ymm0, %ymm0, %ymm0       # sum0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1       # sum1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2       # sum2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3       # sum3 = 0

    # --------------------------------------------------------
    # Inner loop: process 16 columns per iteration (4 ymm loads)
    # --------------------------------------------------------
    movq    %rbx, %rcx                # rcx = n
    shrq    $4, %rcx                  # rcx = n/16
    jz      .Lmatvec_tail_entry

.Lmatvec_inner:
    vmovupd (%rdi,%rdx,8), %ymm4      # A[i, j .. j+3]
    vmovupd 32(%rdi,%rdx,8), %ymm5
    vmovupd 64(%rdi,%rdx,8), %ymm8
    vmovupd 96(%rdi,%rdx,8), %ymm9

    vmovupd (%r15,%rdx,8), %ymm10     # x[j .. j+3]
    vmovupd 32(%r15,%rdx,8), %ymm11
    vmovupd 64(%r15,%rdx,8), %ymm12
    vmovupd 96(%r15,%rdx,8), %ymm13

    vfmadd231pd %ymm10, %ymm4, %ymm0
    vfmadd231pd %ymm11, %ymm5, %ymm1
    vfmadd231pd %ymm12, %ymm8, %ymm2
    vfmadd231pd %ymm13, %ymm9, %ymm3

    addq    $16, %rdx
    decq    %rcx
    jnz     .Lmatvec_inner

.Lmatvec_tail_entry:
    # --------------------------------------------------------
    # Horizontal add of the four partial sums
    # --------------------------------------------------------
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # --------------------------------------------------------
    # Remainder loop (n % 16)
    # --------------------------------------------------------
    movq    %rbx, %rcx
    andq    $15, %rcx                 # rcx = n % 16
    jz      .Lmatvec_store

.Lmatvec_rem:
    vmovsd  (%rdi,%rdx,8), %xmm1      # A[i,j]
    vmovsd  (%r15,%rdx,8), %xmm2      # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    decq    %rcx
    jnz     .Lmatvec_rem

.Lmatvec_store:
    vmovsd  %xmm0, (%r14,%rax,8)      # tmp[i] = dot

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lmatvec_outer

.Lmatvec_done:
    # ============================================================
    # Phase 2: y = alpha*tmp + beta*(B*x)   (fused, no extra temporaries)
    # ============================================================
    xorl    %eax, %eax                # row index i = 0
    testq   %rbx, %rbx
    jle     .Lfused_done

.Lfused_outer:
    leaq    (%r13,%rax,8), %rdi       # B + i*n*8
    xorl    %edx, %edx                # column index j = 0

    vxorpd  %ymm0, %ymm0, %ymm0       # sum0
    vxorpd  %ymm1, %ymm1, %ymm1       # sum1
    vxorpd  %ymm2, %ymm2, %ymm2       # sum2
    vxorpd  %ymm3, %ymm3, %ymm3       # sum3

    movq    %rbx, %rcx
    shrq    $4, %rcx                  # n/16
    jz      .Lfused_tail_entry

.Lfused_inner:
    vmovupd (%rdi,%rdx,8), %ymm4      # B[i, j..j+3]
    vmovupd 32(%rdi,%rdx,8), %ymm5
    vmovupd 64(%rdi,%rdx,8), %ymm8
    vmovupd 96(%rdi,%rdx,8), %ymm9

    vmovupd (%r15,%rdx,8), %ymm10     # x[j..j+3]
    vmovupd 32(%r15,%rdx,8), %ymm11
    vmovupd 64(%r15,%rdx,8), %ymm12
    vmovupd 96(%r15,%rdx,8), %ymm13

    vfmadd231pd %ymm10, %ymm4, %ymm0
    vfmadd231pd %ymm11, %ymm5, %ymm1
    vfmadd231pd %ymm12, %ymm8, %ymm2
    vfmadd231pd %ymm13, %ymm9, %ymm3

    addq    $16, %rdx
    decq    %rcx
    jnz     .Lfused_inner

.Lfused_tail_entry:
    # horizontal reduction of Bx partials
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = sum(B[i,:]*x)

    # remainder
    movq    %rbx, %rcx
    andq    $15, %rcx
    jz      .Lfused_combine

.Lfused_rem:
    vmovsd  (%rdi,%rdx,8), %xmm1      # B[i,j]
    vmovsd  (%r15,%rdx,8), %xmm2      # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    decq    %rcx
    jnz     .Lfused_rem

.Lfused_combine:
    # xmm0 = beta * (Bx)
    vmulsd  %xmm7, %xmm0, %xmm0

    # load alpha * tmp[i]
    vmovsd  (%r14,%rax,8), %xmm1      # tmp[i]
    vmulsd  %xmm6, %xmm1, %xmm1       # alpha * tmp[i]

    vaddsd  %xmm1, %xmm0, %xmm0       # y[i] = alpha*tmp[i] + beta*Bx
    vmovsd  %xmm0, (%rbp,%rax,8)      # store y[i]

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lfused_outer

.Lfused_done:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
