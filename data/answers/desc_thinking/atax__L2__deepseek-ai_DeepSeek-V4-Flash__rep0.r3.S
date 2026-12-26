# -----------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#   A: m x n row-major, x: n, y: n output, tmp: m scratch
# -----------------------------------------------------------------------------

    .text
    .globl  atax
    .type   atax, @function

atax:
    # Save callee-saved registers
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # alignment

    # Arguments:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    mov     %rdi, %r12              # m
    mov     %rsi, %r13              # n
    mov     %rdx, %r14              # A
    mov     %rcx, %r15              # x
    mov     %r9, %rbx               # tmp

    # Step 1: tmp[i] = sum_j A[i*n+j] * x[j] for i = 0..m-1
    xor     %r10, %r10              # i = 0
.Ltmp_row_loop:
    cmp     %r12, %r10
    jge     .Ltmp_done

    vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0 (4 doubles)

    # Compute base address: A + i*n
    mov     %r10, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %r11     # &A[i*n]

    xor     %rcx, %rcx              # j = 0
.Ltmp_col_loop:
    cmp     %r13, %rcx
    jge     .Ltmp_col_done

    # Process 4 elements at a time if possible
    mov     %r13, %rax
    sub     %rcx, %rax              # n - j
    cmp     $4, %rax
    jl      .Ltmp_scalar

    vmovupd (%r11,%rcx,8), %ymm1    # A[i*n+j..j+3]
    vmovupd (%r15,%rcx,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    jmp     .Ltmp_col_loop

.Ltmp_scalar:
    # Handle remaining 1-3 elements
    cmp     %r13, %rcx
    jge     .Ltmp_col_done
    vmovsd  (%r11,%rcx,8), %xmm1
    vmovsd  (%r15,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rcx
    jmp     .Ltmp_scalar

.Ltmp_col_done:
    # Reduce ymm0 horizontally to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r10,8)    # tmp[i] = sum

    inc     %r10
    jmp     .Ltmp_row_loop

.Ltmp_done:

    # Step 2: y[j] = sum_i A[i*n+j] * tmp[i] for j = 0..n-1
    xor     %r10, %r10              # j = 0
.Ly_col_loop:
    cmp     %r13, %r10
    jge     .Ldone

    vxorpd  %xmm0, %xmm0, %xmm0     # acc = 0

    xor     %r11, %r11              # i = 0
.Ly_row_loop:
    cmp     %r12, %r11
    jge     .Ly_row_done

    # A[i*n + j] * tmp[i]
    mov     %r11, %rax
    imul    %r13, %rax
    add     %r10, %rax
    lea     (%r14,%rax,8), %rcx     # &A[i*n+j]
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rbx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %r11
    jmp     .Ly_row_loop

.Ly_row_done:
    vmovsd  %xmm0, (%r8,%r10,8)     # y[j] = sum

    inc     %r10
    jmp     .Ly_col_loop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size   atax, .-atax
