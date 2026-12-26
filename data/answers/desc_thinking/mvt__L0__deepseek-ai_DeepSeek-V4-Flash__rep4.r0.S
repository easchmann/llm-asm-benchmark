    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# SysV: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments that are used across loops
    movq    %rdi, %r15           # n
    movq    %rsi, %r12           # x1
    movq    %rdx, %r13           # x2
    movq    %rcx, %r14           # y_1
    movq    %r8, %rbx            # y_2
    movq    %r9, %rax            # A

    # --- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ---
    xorq    %r10, %r10           # i = 0
.L1_outer:
    cmpq    %r15, %r10
    jge     .L1_done
    movq    %rax, %rcx           # ptr = A
    imulq   %r15, %rcx           # i*n
    leaq    (%rcx,%r10,8), %rcx  # ptr = A + i*n*8 (start of row i)
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0 (accumulate in ymm0)
    xorq    %r11, %r11           # j = 0

.L1_inner:
    cmpq    %r15, %r11
    jge     .L1_row_done
    # process up to 4 elements at a time (AVX2)
    leaq    (%r14,%r11,8), %rdx   # &y_1[j]
    leaq    (%rcx,%r11,8), %rsi   # &A[i*n + j]
    movq    %r15, %rdi
    subq    %r11, %rdi           # remaining = n - j

    cmpq    $4, %rdi
    jl      .L1_scalar

    vmovupd (%rdx), %ymm1        # y_1[j..j+3]
    vmovupd (%rsi), %ymm2        # A[i*n + j .. j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # sum += a*y
    addq    $4, %r11
    jmp     .L1_inner

.L1_scalar:
    # scalar tail
    movsd   (%rdx), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    jmp     .L1_inner

.L1_row_done:
    # add scalar sum to x1[i]
    vzeroupper
    vmovsd  (%r12,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r10,8)
    incq    %r10
    jmp     .L1_outer

.L1_done:

    # --- Second loop: x2[i] += sum_j A[j*n + i] * y_2[j] ---
    xorq    %r10, %r10           # i = 0
.L2_outer:
    cmpq    %r15, %r10
    jge     .L2_done
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0
    xorq    %r11, %r11           # j = 0

.L2_inner:
    cmpq    %r15, %r11
    jge     .L2_row_done
    # compute pointer to A[j*n + i] = A + (j*n + i)*8
    imulq   %r15, %rcx           # j*n (in rcx temporarily)
    addq    %r10, %rcx           # j*n + i
    leaq    (%rax,%rcx,8), %rsi  # &A[j*n+i]
    leaq    (%rbx,%r11,8), %rdx  # &y_2[j]
    movq    %r15, %rdi
    subq    %r11, %rdi           # remaining

    cmpq    $4, %rdi
    jl      .L2_scalar

    vmovupd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r11
    jmp     .L2_inner

.L2_scalar:
    movsd   (%rdx), %xmm1
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    jmp     .L2_inner

.L2_row_done:
    vzeroupper
    vmovsd  (%r13,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r10,8)
    incq    %r10
    jmp     .L2_outer

.L2_done:

    # restore registers and return
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mvt, .-mvt
