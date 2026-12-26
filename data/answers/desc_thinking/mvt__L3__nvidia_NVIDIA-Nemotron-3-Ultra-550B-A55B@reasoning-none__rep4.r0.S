.section .text
.global mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V AMD64 ABI register mapping:
# %rdi = n
# %rsi = x1
# %rdx = x2
# %rcx = y_1
# %r8  = y_2
# %r9  = A

mvt:
    # Prologue: save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx       # rbx = n
    movq    %rsi, %rbp       # rbp = x1
    movq    %rdx, %r12       # r12 = x2
    movq    %rcx, %r13       # r13 = y_1
    movq    %r8,  %r14       # r14 = y_2
    movq    %r9,  %r15       # r15 = A

    testq   %rbx, %rbx
    jle     .Ldone           # if n <= 0, nothing to do (n>=1 per spec, but safe)

    xorl    %eax, %eax       # row index i = 0

.Louter_loop:
    # --- Compute x1[i] += sum_j A[i,j] * y_1[j] ---
    # A_row = A + i * n * 8
    movq    %rax, %rdi
    imulq   %rbx, %rdi       # rdi = i * n
    leaq    (%r15,%rdi,8), %rdi  # rdi = A_row pointer

    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = sum vector (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1    # ymm1 = sum vector (next 4)
    vxorpd  %ymm2, %ymm2, %ymm2    # ymm2 = sum vector (next 4)
    vxorpd  %ymm3, %ymm3, %ymm3    # ymm3 = sum vector (next 4)

    xorl    %ecx, %ecx       # j = 0
.Linner_x1_vec:
    cmpq    %rbx, %rcx
    jae     .Linner_x1_vec_end
    # Load 4 doubles from A_row and y_1
    vmovupd (%rdi,%rcx,8), %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0
    addq    $4, %rcx
    cmpq    %rbx, %rcx
    jae     .Linner_x1_vec_end
    vmovupd (%rdi,%rcx,8), %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm1
    addq    $4, %rcx
    cmpq    %rbx, %rcx
    jae     .Linner_x1_vec_end
    vmovupd (%rdi,%rcx,8), %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm2
    addq    $4, %rcx
    cmpq    %rbx, %rcx
    jae     .Linner_x1_vec_end
    vmovupd (%rdi,%rcx,8), %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm3
    addq    $4, %rcx
    jmp     .Linner_x1_vec
.Linner_x1_vec_end:

    # Horizontal add of ymm0..ymm3
    vhaddpd %ymm1, %ymm0, %ymm0    # ymm0 = [0+1, 2+3, 4+5, 6+7] from ymm0,ymm1
    vhaddpd %ymm3, %ymm2, %ymm2    # ymm2 = [0+1, 2+3, 4+5, 6+7] from ymm2,ymm3
    vaddpd  %ymm2, %ymm0, %ymm0    # ymm0 += ymm2
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1  # swap high/low 128-bit lanes
    vaddpd  %ymm1, %ymm0, %ymm0    # ymm0 = full sum in all lanes (low 128 has sum)
    vextractf128 $0x1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # scalar sum in xmm0

    # Add to x1[i]
    vmovsd  (%rbp,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rax,8)

    # --- Compute x2[i] += sum_j A[j,i] * y_2[j] (A^T * y_2) ---
    vxorpd  %xmm0, %xmm0, %xmm0    # scalar sum for x2
    xorl    %ecx, %ecx             # j = 0
.Linner_x2_scalar:
    cmpq    %rbx, %rcx
    jae     .Linner_x2_end
    # Load A[j,i] = A[j*n + i]
    movq    %rcx, %rdi
    imulq   %rbx, %rdi
    addq    %rax, %rdi
    vmovsd  (%r15,%rdi,8), %xmm1   # A[j,i]
    vmovsd  (%r14,%rcx,8), %xmm2   # y_2[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Linner_x2_scalar
.Linner_x2_end:

    # Add to x2[i]
    vmovsd  (%r12,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rax,8)

    incq    %rax
    cmpq    %rbx, %rax
    jne     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
