# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V AMD64 calling convention:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Only the lower triangle (j <= i) of C is updated. For each row i, the
# values alpha*A[i][k] are cached in a stack buffer of m doubles. The
# accumulation C[i][j] += (alpha*A[i][k]) * A[j][k] is done sequentially
# over k, which matches the reference evaluation order.

    .text
    .globl syrk
    .type syrk, @function

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    mov     %rsp, %rbp                 # save original stack pointer

    # Reserve m doubles on the stack for the alpha*A[i][k] buffer.
    mov     %rsi, %rax
    shl     $3, %rax
    sub     %rax, %rsp
    and     $-16, %rsp

    mov     %rdi, %r8                  # r8  = n
    mov     %rsi, %r9                  # r9  = m
    mov     %rdx, %r11                 # r11 = C base
    mov     %rcx, %r12                 # r12 = A base
    xor     %r10, %r10                 # r10 = i

.Li:
    cmp     %r8, %r10                  # if i >= n, done
    jge     .Ldone

    # r13 = &C[i*n]
    mov     %r10, %rax
    imul    %r8, %rax
    lea     (%r11,%rax,8), %r13

    # r14 = &A[i*m]
    mov     %r10, %rax
    imul    %r9, %rax
    lea     (%r12,%rax,8), %r14

    # Scale lower-triangle part of row i: C[i][j] *= beta, for j <= i
    xor     %rbx, %rbx                 # j = 0
.Lscale:
    cmp     %r10, %rbx
    jg      .Lscale_done               # j > i: finished
    movsd   (%r13,%rbx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13,%rbx,8)
    inc     %rbx
    jmp     .Lscale
.Lscale_done:

    # Fill buffer: buf[k] = alpha * A[i][k]
    xor     %rbx, %rbx                 # k = 0
.Lfill:
    cmp     %r9, %rbx
    jge     .Lfill_done
    movsd   (%r14,%rbx,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsp,%rbx,8)
    inc     %rbx
    jmp     .Lfill
.Lfill_done:

    # For j = 0..i: C[i][j] += sum_k buf[k] * A[j][k], accumulated in order
    xor     %r15, %r15                 # j = 0
.Lj:
    cmp     %r10, %r15
    jg      .Lj_done                   # j > i: finished

    # rsi = &A[j*m]
    mov     %r15, %rax
    imul    %r9, %rax
    lea     (%r12,%rax,8), %rsi

    movsd   (%r13,%r15,8), %xmm2       # acc = C[i][j]
    xor     %rbx, %rbx                 # k = 0
.Lk:
    cmp     %r9, %rbx
    jge     .Lk_done
    movsd   (%rsp,%rbx,8), %xmm3       # alpha * A[i][k]
    mulsd   (%rsi,%rbx,8), %xmm3       # * A[j][k]
    addsd   %xmm3, %xmm2               # acc += product
    inc     %rbx
    jmp     .Lk
.Lk_done:
    movsd   %xmm2, (%r13,%r15,8)       # C[i][j] = acc
    inc     %r15
    jmp     .Lj
.Lj_done:

    inc     %r10
    jmp     .Li

.Ldone:
    mov     %rbp, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
