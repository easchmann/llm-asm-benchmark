# syrk: void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# for (i = 0; i < n; i++) {
#     for (j = 0; j <= i; j++) C[i*n+j] *= beta;
#     for (k = 0; k < m; k++)
#         for (j = 0; j <= i; j++)
#             C[i*n+j] += alpha * A[i*m+k] * A[j*m+k];
# }

    .text
    .globl syrk
    .type syrk, @function

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx      # rbx = n
    mov  %rsi, %r12      # r12 = m
    mov  %rdx, %r13      # r13 = C
    mov  %rcx, %r14      # r14 = A
    # xmm0 = alpha, xmm1 = beta (kept untouched across the whole function)

    xor  %r15, %r15      # i = 0

.Louter:
    cmp  %rbx, %r15
    jge  .Ldone

    # r10 = i + 1  (number of valid j's: 0..i)
    lea  1(%r15), %r10

    # r11 = C row pointer for row i:  C + (i*n)*8
    mov  %r15, %rax
    imul %rbx, %rax
    lea  (%r13,%rax,8), %r11

    # ---- scale pass: C[i*n+j] *= beta, for j = 0..i ----
    xor  %rcx, %rcx
.Lscale_loop:
    cmp  %r10, %rcx
    jge  .Lscale_done

    movsd (%r11,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r11,%rcx,8)

    inc  %rcx
    jmp  .Lscale_loop
.Lscale_done:

    # ---- rank-k update: for k = 0..m-1, for j = 0..i: C[i*n+j] += alpha*A[i*m+k]*A[j*m+k] ----
    xor  %r8, %r8        # k = 0
.Lk_loop:
    cmp  %r12, %r8
    jge  .Lk_done

    # xmm3 = alpha * A[i*m+k]
    mov  %r15, %rax
    imul %r12, %rax       # i*m
    add  %r8, %rax        # i*m+k
    movsd (%r14,%rax,8), %xmm3
    mulsd %xmm0, %xmm3

    xor  %rcx, %rcx       # j = 0
.Lj_loop:
    cmp  %r10, %rcx
    jge  .Lj_done

    # xmm4 = (alpha*A[i*m+k]) * A[j*m+k]
    mov  %rcx, %rax
    imul %r12, %rax       # j*m
    add  %r8, %rax        # j*m+k
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm3, %xmm4

    movsd (%r11,%rcx,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11,%rcx,8)

    inc  %rcx
    jmp  .Lj_loop
.Lj_done:

    inc  %r8
    jmp  .Lk_loop
.Lk_done:

    inc  %r15
    jmp  .Louter

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size syrk, .-syrk
