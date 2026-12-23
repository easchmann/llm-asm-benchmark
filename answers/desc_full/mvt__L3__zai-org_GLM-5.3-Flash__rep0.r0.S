# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n+j] * y_1[j]   (row-wise dot products)
#   x2[i] += sum_j A[j*n+i] * y_2[j]   (implemented as row-wise AXPYs over x2)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl mvt

mvt:
    # Args: rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %r10              # r10 = n
    mov    %rsi, %r12              # r12 = x1
    mov    %rcx, %r13              # r13 = y_1
    mov    %rdx, %r14              # r14 = x2
    mov    %r8,  %r15              # r15 = y_2
    xor    %r11d, %r11d            # r11 = i (loop index for both parts)

    # ---------------- Part 1: x1[i] += dot(row_i(A), y_1) ----------------
.Lrow_loop:
    cmp    %r10, %r11
    jge    .Lrow_done

    mov    %r11, %rax
    imul   %r10, %rax              # rax = i*n (element offset)
    lea    (%r9,%rax,8), %rdx      # rdx = pointer to row i of A

    vxorpd %ymm0, %ymm0, %ymm0     # accumulator
    xor    %ecx, %ecx              # rcx = j
    lea    -3(%r10), %r8           # r8 = n-3 (vector loop limit)

.Ldot_vec:
    cmp    %r8, %rcx
    jge    .Ldot_tail
    vmovupd (%r13,%rcx,8), %ymm1   # y_1[j..j+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # A[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # acc += y_1 * A
    add    $4, %rcx
    jmp    .Ldot_vec

.Ldot_tail:
    cmp    %r10, %rcx
    jge    .Ldot_hadd
    vmovsd (%r13,%rcx,8), %xmm1    # y_1[j]
    vmovsd (%rdx,%rcx,8), %xmm2    # A[i][j]
    vfmadd231sd %xmm2, %xmm1, %xmm0    # acc += y_1[j] * A[i][j]
    inc    %rcx
    jmp    .Ldot_tail

.Ldot_hadd:
    vextractf128 $1, %ymm0, %xmm3  # high half
    vaddpd  %xmm3, %xmm0, %xmm0    # pairwise add
    vhaddpd %xmm0, %xmm0, %xmm0    # low lane = total sum
    vmovsd  (%r12,%r11,8), %xmm1   # x1[i]
    vaddsd  %xmm0, %xmm1, %xmm1    # x1[i] += sum
    vmovsd  %xmm1, (%r12,%r11,8)

    inc    %r11
    jmp    .Lrow_loop
.Lrow_done:

    # ---------------- Part 2: x2[i] += sum_j A[j][i] * y_2[j] ------------
    # For each row j: x2[0..n-1] += y_2[j] * A[j][0..n-1]
.Lcol_loop:
    cmp    %r10, %r11
    jge    .Ldone

    mov    %r11, %rax
    imul   %r10, %rax              # rax = j*n
    lea    (%r9,%rax,8), %rdx      # rdx = pointer to row j of A
    vbroadcastsd (%r15,%r11,8), %ymm2  # all lanes = y_2[j]

    xor    %ecx, %ecx              # rcx = i
    lea    -3(%r10), %r8           # r8 = n-3 (vector loop limit)

.Lcol_vec:
    cmp    %r8, %rcx
    jge    .Lcol_tail
    vmovupd (%rdx,%rcx,8), %ymm0   # A[j][i..i+3]
    vmovupd (%r14,%rcx,8), %ymm1   # x2[i..i+3]
    vfmadd231pd %ymm0, %ymm2, %ymm1    # x2 += y_2[j] * A[j][i..]
    vmovupd %ymm1, (%r14,%rcx,8)
    add    $4, %rcx
    jmp    .Lcol_vec

.Lcol_tail:
    cmp    %r10, %rcx
    jge    .Lcol_next
    vmovsd  (%rdx,%rcx,8), %xmm0   # A[j][i]
    vmulsd  %xmm2, %xmm0, %xmm0    # *= y_2[j]
    vmovsd  (%r14,%rcx,8), %xmm1   # x2[i]
    vaddsd  %xmm0, %xmm1, %xmm1    # x2[i] += product
    vmovsd  %xmm1, (%r14,%rcx,8)
    inc    %rcx
    jmp    .Lcol_tail

.Lcol_next:
    inc    %r11
    jmp    .Lcol_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    vzeroupper
    ret
