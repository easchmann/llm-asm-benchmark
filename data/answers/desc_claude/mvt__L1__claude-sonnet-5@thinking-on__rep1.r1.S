# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# for each row i:    x1[i] += sum_j A[i*n+j] * y_1[j]
# for each column i: x2[i] += sum_j A[j*n+i] * y_2[j]
#   (computed as: for each row j: x2[:] += A[j*n+:] * y_2[j])

.globl mvt
.text
.p2align 4
mvt:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp

    mov    %rdi, %r12          # r12 = n
    test   %r12, %r12
    jle    .Ldone

    lea    (%r12,%r12,0), %r13 # placeholder, fixed below

    mov    %r12, %r13
    shl    $3, %r13            # r13 = n*8 (row stride in bytes)

    ##########################################################
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    ##########################################################
    mov    %r9, %r14           # r14 = pointer to current row of A (rowptr)
    xor    %r15, %r15          # r15 = i

.Lloop1_i:
    cmp    %r12, %r15
    jge    .Lloop1_done

    vxorpd %ymm0, %ymm0, %ymm0  # accumulator (4 doubles)
    mov    %r14, %rbx          # rbx = row pointer (A + i*n)
    mov    %rcx, %rbp          # rbp = y_1 pointer
    mov    %r12, %rax          # rax = remaining count = n

.Lloop1_j_vec:
    cmp    $4, %rax
    jl     .Lloop1_j_tail
    vmovupd (%rbx), %ymm1
    vmovupd (%rbp), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $32, %rbx
    add    $32, %rbp
    sub    $4, %rax
    jmp    .Lloop1_j_vec

.Lloop1_j_tail:
    # horizontal sum of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lloop1_j_scalar:
    test   %rax, %rax
    jz     .Lloop1_j_end
    vmovsd (%rbx), %xmm1
    vmovsd (%rbp), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rbx
    add    $8, %rbp
    dec    %rax
    jmp    .Lloop1_j_scalar

.Lloop1_j_end:
    vmovsd (%rsi,%r15,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%r15,8)

    add    %r13, %r14          # rowptr += n*8
    inc    %r15
    jmp    .Lloop1_i

.Lloop1_done:

    ##########################################################
    # Loop 2: for each row j: x2[:] += A[j*n+:] * y_2[j]
    ##########################################################
    mov    %r9, %r14           # r14 = pointer to current row of A
    xor    %r15, %r15          # r15 = j

.Lloop2_j:
    cmp    %r12, %r15
    jge    .Lloop2_done

    vmovsd (%r8,%r15,8), %xmm1   # scalar y_2[j]
    vbroadcastsd %xmm1, %ymm0     # broadcast to all 4 lanes

    mov    %r14, %rbx          # rbx = row pointer (A + j*n)
    mov    %rdx, %rbp          # rbp = x2 pointer
    mov    %r12, %rax          # rax = remaining count = n

.Lloop2_i_vec:
    cmp    $4, %rax
    jl     .Lloop2_i_tail
    vmovupd (%rbx), %ymm2
    vmovupd (%rbp), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbp)
    add    $32, %rbx
    add    $32, %rbp
    sub    $4, %rax
    jmp    .Lloop2_i_vec

.Lloop2_i_tail:
    test   %rax, %rax
    jz     .Lloop2_i_end
    vmovsd (%rbx), %xmm2
    vmovsd (%rbp), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbp)
    add    $8, %rbx
    add    $8, %rbp
    dec    %rax
    jmp    .Lloop2_i_tail

.Lloop2_i_end:
    add    %r13, %r14          # rowptr += n*8
    inc    %r15
    jmp    .Lloop2_j

.Lloop2_done:

.Ldone:
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
