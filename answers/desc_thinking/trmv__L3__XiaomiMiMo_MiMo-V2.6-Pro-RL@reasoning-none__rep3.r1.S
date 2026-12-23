    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#
# Parameters (System V):
#   rdi = n
#   rsi = L (row-major, leading dimension = n)
#   rdx = x
#   rcx = y

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = L
    movq    %rdx, %r10         # r10 = x
    movq    %rcx, %r11         # r11 = y

    leaq    0(,%r8,8), %r12    # r12 = n * 8 (row stride in bytes)

    movq    $0, %rbx           # rbx = i (row index)

.L_row_loop:
    cmpq    %r8, %rbx
    jge     .L_done

    # Compute base of row i in L: L + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r9, %rax          # rax = &L[i][0]

    # Inner loop: j >= 0; j < rbx+1
    # We'll process 4 doubles at a time while j+4 <= rbx+1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    leaq    1(%rbx), %r13      # r13 = i + 1  (number of terms)

    xorq    %r14, %r14         # j = 0

.L_vec_loop:
    leaq    4(%r14), %r15
    cmpq    %r13, %r15
    jg      .L_scalar_remainder

    # Process 4 doubles
    vmovupd (%rax, %r14, 8), %ymm10           # L[i][j..j+3]
    vmovupd (%r10, %r14, 8), %ymm11           # x[j..j+3]
    vfmadd231pd %ymm10, %ymm11, %ymm0

    addq    $4, %r14
    jmp     .L_vec_loop

.L_scalar_remainder:
    cmpq    %r13, %r14
    jge     .L_reduce

    vmovsd  (%rax, %r14, 8), %xmm10
    vmovsd  (%r10, %r14, 8), %xmm11
    vfmadd231sd %xmm10, %xmm11, %xmm0

    incq    %r14
    jmp     .L_scalar_remainder

.L_reduce:
    # Sum both halves of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0

    vmovsd   %xmm0, (%r11, %rbx, 8)

    incq    %rbx
    jmp     .L_row_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
