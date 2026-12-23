    .text
    .globl  atax
    .type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp               # keep stack aligned

    # Save registers that hold arguments
    movq    %rdi, %r10             # m
    movq    %rsi, %r11             # n
    movq    %rdx, %r12             # A
    movq    %rcx, %r13             # x
    movq    %r8,  %r14             # y
    movq    %r9,  %r15             # tmp

    # --- Step 1: tmp = A * x   (tmp has m entries) ---
    xorl    %ebx, %ebx             # i = 0
.L1_outer:
    cmpq    %r10, %rbx             # i < m ?
    jge     .L1_done

    xorpd   %xmm0, %xmm0           # sum = 0.0
    xorl    %ecx, %ecx             # j = 0

    # Compute offset base for this row: row_base = A + i*n
    movq    %rbx, %rax
    imulq   %r11, %rax             # i*n
    leaq    (%r12,%rax,8), %r8     # &A[i*n]  (double*)

.L1_inner:
    cmpq    %r11, %rcx             # j < n ?
    jge     .L1_inner_done

    movsd   (%r8,%rcx,8), %xmm1    # A[i*n + j]
    mulsd   (%r13,%rcx,8), %xmm1   # * x[j]
    addsd   %xmm1, %xmm0           # sum += ...

    incq    %rcx
    jmp     .L1_inner

.L1_inner_done:
    movsd   %xmm0, (%r15,%rbx,8)   # tmp[i] = sum
    incq    %rbx
    jmp     .L1_outer

.L1_done:

    # --- Step 2: y = A^T * tmp   (y has n entries) ---
    xorl    %ebx, %ebx             # j = 0
.L2_outer:
    cmpq    %r11, %rbx             # j < n ?
    jge     .L2_done

    xorpd   %xmm0, %xmm0           # sum = 0.0
    xorl    %ecx, %ecx             # i = 0

    # For transpose: sum += A[i*n + j] * tmp[i]
.L2_inner:
    cmpq    %r10, %rcx             # i < m ?
    jge     .L2_inner_done

    movq    %rcx, %rax
    imulq   %r11, %rax             # i*n
    addq    %rbx, %rax             # i*n + j
    movsd   (%r12,%rax,8), %xmm1   # A[i*n + j]
    mulsd   (%r15,%rcx,8), %xmm1   # * tmp[i]
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .L2_inner

.L2_inner_done:
    movsd   %xmm0, (%r14,%rbx,8)   # y[j] = sum
    incq    %rbx
    jmp     .L2_outer

.L2_done:

    # Cleanup
    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   atax, .-atax
