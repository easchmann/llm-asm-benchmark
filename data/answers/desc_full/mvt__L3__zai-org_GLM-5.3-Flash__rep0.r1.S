# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]   (dot product of row i with y_1)
# x2[i] += sum_j A[j*n+i] * y_2[j]   (done as AXPYs over rows of A)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses SSE2/AVX/AVX2 (FMA3). No AVX-512. No function calls.

    .text
    .globl mvt

mvt:
    # Args: rdi=n  rsi=x1  rdx=x2  rcx=y_1  r8=y_2  r9=A
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %r10              # r10 = n
    mov    %rsi, %r11              # r11 = x1
    mov    %rdx, %r12              # r12 = x2
    mov    %rcx, %r13              # r13 = y_1
    mov    %r8,  %r14              # r14 = y_2
    # r9 = A

    # ---------------- Part 1: x1[i] += dot(row_i(A), y_1) ----------------
    xor    %r15d, %r15d            # r15 = i
.Lrow_loop:
    cmp    %r10, %r15
    jge    .Lrow_done

    mov    %r15, %rax
    imul   %r10, %rax              # rax = i*n (element offset)
    lea    (%r9,%rax,8), %rbx      # rbx = pointer to row i of A

    vxorpd %ymm0, %ymm0, %ymm0     # vector accumulator (4 lanes)
    vxorpd %xmm4, %xmm4, %xmm4     # scalar accumulator for the tail
    mov    %r10, %rcx
    and    $-4, %rcx               # rcx = n & ~3 (vector loop count)
    xor    %edx, %edx              # rdx = j

.Ldot_vec:
    cmp    %rcx, %rdx
    jge    .Ldot_tail
    vmovupd (%r13,%rdx,8), %ymm1   # y_1[j..j+3]
    vmovupd (%rbx,%rdx,8), %ymm2   # A[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0    # acc += y_1 * A
    add    $4, %rdx
    jmp    .Ldot_vec

.Ldot_tail:
    cmp    %r10, %rdx
    jge    .Ldot_fin
    vmovsd (%r13,%rdx,8), %xmm1    # y_1[j]
    vmovsd (%rbx,%rdx,8), %xmm2    # A[i][j]
    vfmadd231sd %xmm2, %xmm1, %xmm4    # scalar acc += y_1[j]*A[i][j]
    inc    %rdx
    jmp    .Ldot_tail

.Ldot_fin:
    # NOTE: scalar (VEX.128) FMA into %xmm0 would zero ymm0[255:128],
    # so the tail is kept in %xmm4 and added after the reduction.
    vextractf128 $1, %ymm0, %xmm2  # high two lanes
    vaddpd  %xmm2, %xmm0, %xmm0    # [l0+l2, l1+l3]
    vhaddpd %xmm0, %xmm0, %xmm0    # lane 0 = vector-part total
    vaddsd  %xmm4, %xmm0, %xmm0    # add scalar tail
    vmovsd  (%r11,%r15,8), %xmm1   # x1[i]
    vaddsd  %xmm0, %xmm1, %xmm1    # x1[i] += sum
    vmovsd  %xmm1, (%r11,%r15,8)

    inc    %r15
    jmp    .Lrow_loop
.Lrow_done:

    # ---------------- Part 2: x2[i] += sum_j A[j][i] * y_2[j] ------------
    # For each row j: x2[0..n-1] += y_2[j] * A[j][0..n-1]
    xor    %r15d, %r15d            # r15 = j (fresh counter!)
.Lcol_loop:
    cmp    %r10, %r15
    jge    .Ldone

    mov    %r15, %rax
    imul   %r10, %rax              # rax = j*n
    lea    (%r9,%rax,8), %rbx      # rbx = pointer to row j of A
    vbroadcastsd (%r14,%r15,8), %ymm2  # all lanes = y_2[j]

    mov    %r10, %rcx
    and    $-4, %rcx
    xor    %edx, %edx              # rdx = i

.Lcol_vec:
    cmp    %rcx, %rdx
    jge    .Lcol_tail
    vmovupd (%rbx,%rdx,8), %ymm0   # A[j][i..i+3]
    vmovupd (%r12,%rdx,8), %ymm1   # x2[i..i+3]
    vfmadd231pd %ymm0, %ymm2, %ymm1    # x2 += y_2[j] * A[j][i..]
    vmovupd %ymm1, (%r12,%rdx,8)
    add    $4, %rdx
    jmp    .Lcol_vec

.Lcol_tail:
    cmp    %r10, %rdx
    jge    .Lcol_next
    vmovsd  (%rbx,%rdx,8), %xmm0   # A[j][i]
    vmulsd  %xmm2, %xmm0, %xmm0    # *= y_2[j]  (lane 0 of ymm2)
    vmovsd  (%r12,%rdx,8), %xmm1   # x2[i]
    vaddsd  %xmm0, %xmm1, %xmm1    # x2[i] += product
    vmovsd  %xmm1, (%r12,%rdx,8)
    inc    %rdx
    jmp    .Lcol_tail

.Lcol_next:
    inc    %r15
    jmp    .Lcol_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    vzeroupper
    ret
