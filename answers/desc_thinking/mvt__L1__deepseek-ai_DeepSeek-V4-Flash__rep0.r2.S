    .text
    .globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Arguments:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

mvt:
    # Save callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $40, %rsp           # align stack and provide temp storage

    # Save parameters to callee-saved registers / stack
    mov    %rdi, %rbp          # n
    mov    %rsi, %r12          # x1
    mov    %rdx, %r13          # x2
    mov    %rcx, %r14          # y_1
    mov    %r8,  %r15          # y_2
    mov    %r9,  0(%rsp)       # A

    # Check for n == 0
    test   %rbp, %rbp
    jle    .Ldone

    # ========== Row loop for x1 ==========
    xor    %r10d, %r10d       # i = 0
.Lrow_loop:
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    # Row pointer = A + i*n
    mov    %r10, %rax
    imul   %rbp, %rax
    mov    0(%rsp), %r11
    lea    (%r11, %rax, 8), %r11  # r11 = &A[i][0]

    # Column loop j = 0 .. n-1
    xor    %ecx, %ecx       # j = 0

    # Vectorized part: process 4 at a time
    mov    %rbp, %rax
    shr    $2, %rax         # number of 4-element chunks
    mov    %rax, %r8

    test   %r8, %r8
    jz     .Lrow_scalar

.Lrow_vec:
    vmovupd (%r14, %rcx, 8), %ymm1    # y_1[j..j+3]
    vmovupd (%r11, %rcx, 8), %ymm2    # A[i][j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add    $4, %rcx
    dec    %r8
    jnz    .Lrow_vec

.Lrow_scalar:
    cmp    %rbp, %rcx
    jge    .Lrow_done
    movsd  (%r14, %rcx, 8), %xmm1
    mulsd  (%r11, %rcx, 8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    jmp    .Lrow_scalar

.Lrow_done:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Add to x1[i]
    addsd  (%r12, %r10, 8), %xmm0
    movsd  %xmm0, (%r12, %r10, 8)

    inc    %r10
    cmp    %rbp, %r10
    jl     .Lrow_loop

    # ========== Column loop for x2 ==========
    xor    %r10d, %r10d       # i = 0
.Lcol_loop:
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    # Column i: iterate over j
    xor    %ecx, %ecx       # j = 0

    # Vectorized part: process 4 rows at a time
    mov    %rbp, %rax
    shr    $2, %rax
    mov    %rax, %r8

    test   %r8, %r8
    jz     .Lcol_scalar

.Lcol_vec:
    # A[j*n + i]
    mov    %rcx, %rax
    imul   %rbp, %rax
    add    %r10, %rax
    mov    0(%rsp), %r11
    lea    (%r11, %rax, 8), %r11

    vmovupd (%r11), %ymm2          # A[j..j+3][i]
    vmovupd (%r15, %rcx, 8), %ymm1 # y_2[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add    $4, %rcx
    dec    %r8
    jnz    .Lcol_vec

.Lcol_scalar:
    cmp    %rbp, %rcx
    jge    .Lcol_done
    mov    %rcx, %rax
    imul   %rbp, %rax
    add    %r10, %rax
    mov    0(%rsp), %r11
    lea    (%r11, %rax, 8), %r11
    movsd  (%r15, %rcx, 8), %xmm1
    mulsd  (%r11), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %rcx
    jmp    .Lcol_scalar

.Lcol_done:
    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Add to x2[i]
    addsd  (%r13, %r10, 8), %xmm0
    movsd  %xmm0, (%r13, %r10, 8)

    inc    %r10
    cmp    %rbp, %r10
    jl     .Lcol_loop

.Ldone:
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
