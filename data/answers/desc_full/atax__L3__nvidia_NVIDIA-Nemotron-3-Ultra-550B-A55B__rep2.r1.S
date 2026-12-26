.file   "atax.S"
.text
.globl  atax
.type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # m
    movq    %rsi, %r12        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # x
    # r8 = y, r9 = tmp

    # ------------------------------------------------------------
    # Step 1: tmp = A * x   (tmp has m elements)
    # ------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.L_i1:
    cmpq    %r13, %rax
    jge     .L_i1_done

    # Address of row i: A + i * n * 8
    movq    %rax, %rbx
    imulq   %r12, %rbx        # rbx = i * n
    leaq    (%r14,%rbx,8), %rdi   # rdi = &A[i][0]

    # Vectorized dot product over j
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq    %rbx, %rbx        # j = 0
.L_j1_vec:
    cmpq    %r12, %rbx
    jge     .L_j1_vec_done
    leaq    4(%rbx), %rcx
    cmpq    %r12, %rcx
    jg      .L_j1_vec_done

    vmovupd (%r15,%rbx,8), %ymm1        # load 4 x elements
    vmovupd (%rdi,%rbx,8), %ymm2        # load 4 A elements
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rbx
    jmp     .L_j1_vec

.L_j1_vec_done:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)         # tmp[i] = sum

    # Scalar remainder for j
    movq    %rbx, %rcx                # j = rbx
.L_j1_scalar:
    cmpq    %r12, %rcx
    jge     .L_j1_scalar_done
    movsd   (%r15,%rcx,8), %xmm1
    mulsd   (%rdi,%rcx,8), %xmm1
    addsd   (%r9,%rax,8), %xmm1
    movsd   %xmm1, (%r9,%rax,8)
    incq    %rcx
    jmp     .L_j1_scalar

.L_j1_scalar_done:
    incq    %rax
    jmp     .L_i1

.L_i1_done:

    # ------------------------------------------------------------
    # Step 2: y = A^T * tmp   (y has n elements)
    # ------------------------------------------------------------
    # Initialize y to zero
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.L_y_init_vec:
    leaq    4(%rax), %rcx
    cmpq    %r12, %rcx
    jg      .L_y_init_vec_done
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .L_y_init_vec

.L_y_init_vec_done:
.L_y_init_scalar:
    cmpq    %r12, %rax
    jge     .L_y_init_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .L_y_init_scalar

.L_y_init_done:

    # Accumulate: for each i, y += tmp[i] * A[i,:]
    xorq    %rax, %rax                # i = 0
.L_i2:
    cmpq    %r13, %rax
    jge     .L_i2_done

    # Load tmp[i] and broadcast
    vmovsd  (%r9,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm0         # ymm0 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Address of row i
    movq    %rax, %rbx
    imulq   %r12, %rbx
    leaq    (%r14,%rbx,8), %rdi       # rdi = &A[i][0]

    xorq    %rbx, %rbx                # j = 0
.L_j2_vec:
    cmpq    %r12, %rbx
    jge     .L_j2_vec_done
    leaq    4(%rbx), %rcx
    cmpq    %r12, %rcx
    jg      .L_j2_vec_done

    vmovupd (%r8,%rbx,8), %ymm1       # load y[j:j+4]
    vmovupd (%rdi,%rbx,8), %ymm2      # load A[i][j:j+4]
    vmulpd  %ymm0, %ymm2, %ymm2       # tmp[i] * A[i][j:j+4]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rbx,8)       # store back
    addq    $4, %rbx
    jmp     .L_j2_vec

.L_j2_vec_done:
    # Scalar remainder for j
    movq    %rbx, %rcx
.L_j2_scalar:
    cmpq    %r12, %rcx
    jge     .L_j2_scalar_done
    movsd   (%r8,%rcx,8), %xmm1       # y[j]
    movsd   (%rdi,%rcx,8), %xmm4      # A[i][j]
    mulsd   %xmm3, %xmm4              # tmp[i] * A[i][j]
    addsd   %xmm1, %xmm4
    movsd   %xmm4, (%r8,%rcx,8)
    incq    %rcx
    jmp     .L_j2_scalar

.L_j2_scalar_done:
    incq    %rax
    jmp     .L_i2

.L_i2_done:

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   atax, .-atax
