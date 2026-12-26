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

    # Load stack args
    movq 8(%rsp), %r10       # w
    movq 16(%rsp), %r11      # x
    movq 24(%rsp), %r12      # y
    movq 32(%rsp), %r13      # z

    # Preserve alpha/beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Save v1 pointer in r15 (so we can use rcx as a loop counter)
    movq %rcx, %r15

    # If n < 4, scalar path
    cmpq $4, %rdi
    jl  .Lscalar_all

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
    vmovsd (%r8,%rbx,8), %xmm11
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    # Vector loop over j (multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx          # j = 0

.Lp1_j_vec:
    cmpq %rax, %rcx
    jge .Lp1_j_scalar

    vmovupd (%r14,%rcx,8), %ymm0        # A row segment
    vmovupd (%r15,%rcx,8), %ymm1        # v1[j..j+3] (r15 = v1)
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
    movq %rcx, %r14          # use r14 to hold row offset (k*n)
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
    vmulpd %ymm9, %ymm0, %ymm0
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd (%r13,%rbx,8), %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vmovupd %ymm0, (%r11,%rbx,8)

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
    vmulsd %xmm9, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd (%r13,%rbx,8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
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

    # init acc = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # vector loop over j (multiple of 4)
    movq %rdi, %rax
    andq $-4, %rax
    xorl %ecx, %ecx

.Lp3_j_vec:
    cmpq %rax, %rcx
    jge .Lp3_j_scalar

    vmovupd (%r14,%rcx,8), %ymm1        # A[i,j..j+3]
    vmovupd (%r11,%rcx,8), %ymm2        # x[j..j+3]
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0

    addq $4, %rcx
    jmp .Lp3_j_vec

.Lp3_j_scalar:
    cmpq %rdi, %rcx
    jge .Lp3_j_done

    vmovsd (%r14,%rcx,8), %xmm1
    vmovsd (%r11,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0

    incq %rcx
    jmp .Lp3_j_scalar

.Lp3_j_done:
    # w[i] += alpha * acc
    vmovsd (%r10,%rbx,8), %xmm1
    vmulsd %xmm8, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r10,%rbx,8)

    incq %rbx
    jmp .Lp3_i

.Lp3_done:
    jmp .Lexit

# ---- Scalar version for n < 4 ----
.Lscalar_all:
    # Phase 1 scalar
    movq %rdi, %rbp
    xorl %ebx, %ebx          # i

.Ls1_i:
    cmpq %rbp, %rbx
    jge .Ls1_done
    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r14
    vmovsd (%rdx,%rbx,8), %xmm10
    vmovsd (%r8,%rbx,8), %xmm11
    xorl %ecx, %ecx

.Ls1_j:
    cmpq %rdi, %rcx
    jge .Ls1_next
    vmovsd (%r14,%rcx,8), %xmm0
    vmovsd (%r15,%rcx,8), %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vmulsd %xmm10, %xmm1, %xmm3
    vmulsd %xmm11, %xmm2, %xmm4
    vaddsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm0, %xmm5, %xmm0
    vmovsd %xmm0, (%r14,%rcx,8)
    incq %rcx
    jmp .Ls1_j

.Ls1_next:
    incq %rbx
    jmp .Ls1_i

.Ls1_done:

    # Phase 2 scalar
    xorl %ebx, %ebx

.Ls2_col:
    cmpq %rdi, %rbx
    jge .Ls2_done
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx

.Ls2_row:
    cmpq %rdi, %rcx
    jge .Ls2_row_done
    movq %rcx, %r14
    imulq %rdi, %r14
    leaq (%rsi,%r14,8), %r14
    vmovsd (%r14,%rbx,8), %xmm1
    vmovsd (%r12,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0
    incq %rcx
    jmp .Ls2_row

.Ls2_row_done:
    vmovsd (%r11,%rbx,8), %xmm1
    vmulsd %xmm9, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd (%r13,%rbx,8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
    vmovsd %xmm0, (%r11,%rbx,8)
    incq %rbx
    jmp .Ls2_col

.Ls2_done:

    # Phase 3 scalar
    xorl %ebx, %ebx

.Ls3_i:
    cmpq %rdi, %rbx
    jge .Ls3_done
    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r14
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx

.Ls3_j:
    cmpq %rdi, %rcx
    jge .Ls3_j_done
    vmovsd (%r14,%rcx,8), %xmm1
    vmovsd (%r11,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0
    incq %rcx
    jmp .Ls3_j

.Ls3_j_done:
    vmovsd (%r10,%rbx,8), %xmm1
    vmulsd %xmm8, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r10,%rbx,8)
    incq %rbx
    jmp .Ls3_i

.Ls3_done:

.Lexit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
