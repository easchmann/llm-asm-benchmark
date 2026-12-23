    .text
    .globl gemver

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack args at rsp+8 (after return addr) + 6*8 (pushed regs) = 56
    movq 56(%rsp), %r10      # w
    movq 64(%rsp), %r11      # x
    movq 72(%rsp), %r12      # y
    movq 80(%rsp), %r13      # z

    # Broadcast alpha/beta
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    # Save v1 pointer in r15 (so we can use rcx as loop counter)
    movq %rcx, %r15

    # ---- Phase 1: Update A ----
    movq %rdi, %rbp          # rbp = n
    xorl %ebx, %ebx          # i = 0

.Lp1_i:
    cmpq %rbp, %rbx
    jge .Lp1_done

    # row_ptr = A + i*n*8
    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r14

    # Load u1[i], u2[i] and broadcast
    vmovsd (%rdx,%rbx,8), %xmm10
    vmovsd (%r8,%rbx,8),  %xmm11
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    # Vector loop over j (multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax          # number of vector iterations * 4
    xorl %ecx, %ecx          # j = 0

.Lp1_j_vec:
    cmpq %rax, %rcx
    jge .Lp1_j_scalar

    vmovupd (%r14,%rcx,8), %ymm0        # A row segment
    vmovupd (%r15,%rcx,8), %ymm1        # v1[j..j+3]
    vmovupd (%r9,%rcx,8),  %ymm2        # v2[j..j+3]
    vmulpd %ymm10, %ymm1, %ymm3
    vmulpd %ymm11, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm0, %ymm5, %ymm0
    vmovupd %ymm0, (%r14,%rcx,8)

    addq $4, %rcx
    jmp .Lp1_j_vec

.Lp1_j_scalar:
    cmpq %rdi, %rcx
    jge .Lp1_next_i

    vmovsd (%r14,%rcx,8), %xmm0
    vmovsd (%r15,%rcx,8), %xmm1
    vmovsd (%r9,%rcx,8),  %xmm2
    vmulsd %xmm10, %xmm1, %xmm3
    vmulsd %xmm11, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm0, %xmm5, %xmm0
    vmovsd %xmm0, (%r14,%rcx,8)

    incq %rcx
    jmp .Lp1_j_scalar

.Lp1_next_i:
    incq %rbx
    jmp .Lp1_i

.Lp1_done:

    # ---- Phase 2: Update x = x + beta*(A^T*y) + z ----
    # Process 4 columns at a time
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ebx, %ebx          # col block start

.Lp2_col_vec:
    cmpq %rax, %rbx
    jge .Lp2_col_scalar

    # init acc = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # loop over rows k = 0..n-1
    xorl %ecx, %ecx          # k = 0

.Lp2_row_vec:
    cmpq %rdi, %rcx
    jge .Lp2_row_vec_done

    # row_ptr = A + k*n*8
    movq %rcx, %r14
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r14

    # load A[k*n + block .. block+3]
    vmovupd (%r14,%rbx,8), %ymm1
    # load y[k] and broadcast
    vmovsd (%r12,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0

    incq %rcx
    jmp .Lp2_row_vec

.Lp2_row_vec_done:
    # x_new[i..i+3] = old_x + beta*acc + z
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd %ymm9, %ymm0, %ymm0        # beta*acc
    vaddpd %ymm0, %ymm1, %ymm0        # old_x + beta*acc
    vmovupd (%r13,%rbx,8), %ymm2      # z[block..block+3]
    vaddpd %ymm0, %ymm2, %ymm0        # old_x + beta*acc + z
    vmovupd %ymm0, (%r11,%rbx,8)      # store to x

    addq $4, %rbx
    jmp .Lp2_col_vec

.Lp2_col_scalar:
    cmpq %rdi, %rbx
    jge .Lp2_done

    # scalar column
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx

.Lp2_row_scalar:
    cmpq %rdi, %rcx
    jge .Lp2_row_scalar_done

    movq %rcx, %r14
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r14
    vmovsd (%r14,%rbx,8), %xmm1
    vmovsd (%r12,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0

    incq %rcx
    jmp .Lp2_row_scalar

.Lp2_row_scalar_done:
    vmovsd (%r11,%rbx,8), %xmm1
    vmulsd %xmm9, %xmm0, %xmm0        # beta*acc
    vaddsd %xmm0, %xmm1, %xmm0        # old_x + beta*acc
    vmovsd (%r13,%rbx,8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm0        # old_x + beta*acc + z
    vmovsd %xmm0, (%r11,%rbx,8)

    incq %rbx
    jmp .Lp2_col_scalar

.Lp2_done:

    # ---- Phase 3: Update w = w + alpha*(A * x_new) ----
    movq %rdi, %rbp
    xorl %ebx, %ebx          # i = 0

.Lp3_i:
    cmpq %rbp, %rbx
    jge .Lp3_done

    # row_ptr = A + i*n*8
    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r14

    # init acc = 0 in ymm6 (use a separate register to avoid conflicts)
    vxorpd %ymm6, %ymm6, %ymm6

    # vector loop over j (multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx

.Lp3_j_vec:
    cmpq %rax, %rcx
    jge .Lp3_j_scalar

    vmovupd (%r14,%rcx,8), %ymm0        # A[i,j..j+3]
    vmovupd (%r11,%rcx,8), %ymm1        # x[j..j+3]
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm6, %ymm2, %ymm6

    addq $4, %rcx
    jmp .Lp3_j_vec

.Lp3_j_scalar:
    cmpq %rdi, %rcx
    jge .Lp3_j_done

    vmovsd (%r14,%rcx,8), %xmm0
    vmovsd (%r11,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm2
    vaddsd %xmm6, %xmm2, %xmm6   # add to low lane of ymm6 accumulator

    incq %rcx
    jmp .Lp3_j_scalar

.Lp3_j_done:
    # w[i] += alpha * acc  (acc is in xmm6, use scalar multiply)
    vmovsd (%r10,%rbx,8), %xmm0
    # alpha is in xmm8 (broadcast), use scalar from xmm8
    vmovsd %xmm8, %xmm1          # take low double from ymm8
    vmulsd %xmm1, %xmm6, %xmm2   # alpha * acc (low)
    vaddsd %xmm0, %xmm2, %xmm0
    vmovsd %xmm0, (%r10,%rbx,8)

    incq %rbx
    jmp .Lp3_i

.Lp3_done:

.Lexit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
