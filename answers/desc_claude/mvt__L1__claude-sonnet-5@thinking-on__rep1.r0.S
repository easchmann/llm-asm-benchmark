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
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15
    push   rbp

    mov    r12, rdi          # r12 = n
    test   r12, r12
    jle    .Ldone

    lea    r13, [r12*8]      # r13 = n*8 (row stride in bytes)

    ##########################################################
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    ##########################################################
    mov    r14, r9           # r14 = pointer to current row of A (rowptr)
    xor    r15, r15          # r15 = i

.Lloop1_i:
    cmp    r15, r12
    jge    .Lloop1_done

    vxorpd ymm0, ymm0, ymm0  # accumulator (4 doubles)
    mov    rbx, r14          # rbx = row pointer (A + i*n)
    mov    rbp, rcx          # rbp = y_1 pointer
    mov    rax, r12          # rax = remaining count = n

.Lloop1_j_vec:
    cmp    rax, 4
    jl     .Lloop1_j_tail
    vmovupd ymm1, [rbx]
    vmovupd ymm2, [rbp]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add    rbx, 32
    add    rbp, 32
    sub    rax, 4
    jmp    .Lloop1_j_vec

.Lloop1_j_tail:
    # horizontal sum of ymm0 into xmm0[0]
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1
    vhaddpd xmm0, xmm0, xmm0

.Lloop1_j_scalar:
    test   rax, rax
    jz     .Lloop1_j_end
    vmovsd xmm1, [rbx]
    vmovsd xmm2, [rbp]
    vmulsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    add    rbx, 8
    add    rbp, 8
    dec    rax
    jmp    .Lloop1_j_scalar

.Lloop1_j_end:
    vmovsd xmm1, [rsi + r15*8]
    vaddsd xmm1, xmm1, xmm0
    vmovsd [rsi + r15*8], xmm1

    add    r14, r13          # rowptr += n*8
    inc    r15
    jmp    .Lloop1_i

.Lloop1_done:

    ##########################################################
    # Loop 2: for each row j: x2[:] += A[j*n+:] * y_2[j]
    ##########################################################
    mov    r14, r9           # r14 = pointer to current row of A
    xor    r15, r15          # r15 = j

.Lloop2_j:
    cmp    r15, r12
    jge    .Lloop2_done

    vmovsd xmm1, [r8 + r15*8]   # scalar y_2[j]
    vbroadcastsd ymm0, xmm1     # broadcast to all 4 lanes

    mov    rbx, r14          # rbx = row pointer (A + j*n)
    mov    rbp, rdx          # rbp = x2 pointer
    mov    rax, r12          # rax = remaining count = n

.Lloop2_i_vec:
    cmp    rax, 4
    jl     .Lloop2_i_tail
    vmovupd ymm2, [rbx]
    vmovupd ymm3, [rbp]
    vmulpd  ymm2, ymm2, ymm0
    vaddpd  ymm3, ymm3, ymm2
    vmovupd [rbp], ymm3
    add    rbx, 32
    add    rbp, 32
    sub    rax, 4
    jmp    .Lloop2_i_vec

.Lloop2_i_tail:
    test   rax, rax
    jz     .Lloop2_i_end
    vmovsd xmm2, [rbx]
    vmovsd xmm3, [rbp]
    vmulsd xmm2, xmm2, xmm0
    vaddsd xmm3, xmm3, xmm2
    vmovsd [rbp], xmm3
    add    rbx, 8
    add    rbp, 8
    dec    rax
    jmp    .Lloop2_i_tail

.Lloop2_i_end:
    add    r14, r13          # rowptr += n*8
    inc    r15
    jmp    .Lloop2_j

.Lloop2_done:

.Ldone:
    pop    rbp
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret
