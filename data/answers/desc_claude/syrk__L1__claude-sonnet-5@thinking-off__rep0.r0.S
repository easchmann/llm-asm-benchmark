# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for i in 0..n-1:
#   for j in 0..i:
#     C[i*n+j] = beta*C[i*n+j] + alpha * sum_{k=0}^{m-1} A[i*m+k]*A[j*m+k]

.globl syrk
.type syrk,@function

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Save args into stable registers
    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r10         # C
    movq    %rcx, %r11         # A

    # Save alpha/beta scalar (xmm0/xmm1) - keep in xmm registers across calls since we don't call anything
    movsd   %xmm0, %xmm8       # alpha
    movsd   %xmm1, %xmm9       # beta

    xorq    %r12, %r12         # i = 0

.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # row A_i pointer = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13   # A_i = A + i*m*8  -> r13

    # C row pointer: C + i*n*8
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %rbp   # Crow = C + i*n*8 -> rbp

    xorq    %r14, %r14            # j = 0

.Lcol_loop:
    cmpq    %r12, %r14
    jg      .Lcol_done            # j must be <= i

    # row A_j pointer = A + j*m*8
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r15   # A_j

    # compute dot product sum_{k=0}^{m-1} A_i[k]*A_j[k]
    xorq    %rcx, %rcx            # k = 0 (rcx now free, reuse)
    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator vector (4 doubles)

    movq    %r9, %rdx             # m
    movq    %rdx, %rax
    andq    $-4, %rax             # m rounded down to multiple of 4

.Ldot_vec_loop:
    cmpq    %rax, %rcx
    jge     .Ldot_vec_done
    vmovupd (%r13,%rcx,8), %ymm5
    vmovupd (%r15,%rcx,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Ldot_vec_loop

.Ldot_vec_done:
    # horizontal sum of ymm4 into xmm4 (scalar)
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   # xmm4[0] = sum

    # scalar tail
.Ldot_scalar_loop:
    cmpq    %rdx, %rcx
    jge     .Ldot_scalar_done
    vmovsd  (%r13,%rcx,8), %xmm5
    vmovsd  (%r15,%rcx,8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rcx
    jmp     .Ldot_scalar_loop

.Ldot_scalar_done:
    # xmm4 = dot product
    vmulsd  %xmm8, %xmm4, %xmm4      # alpha * dot

    # load C[i][j]
    vmovsd  (%rbp,%r14,8), %xmm5
    vmulsd  %xmm9, %xmm5, %xmm5      # beta * C[i][j]
    vaddsd  %xmm4, %xmm5, %xmm5

    vmovsd  %xmm5, (%rbp,%r14,8)

    incq    %r14
    jmp     .Lcol_loop

.Lcol_done:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk, .-syrk
