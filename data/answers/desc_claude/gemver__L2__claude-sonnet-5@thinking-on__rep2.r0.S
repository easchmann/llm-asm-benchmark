# gemver.S
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Steps (in order):
#   A = A + u1*v1^T + u2*v2^T
#   x = x + beta * A^T * y + z
#   w = w + alpha * A * x
#
# SysV x86-64 calling convention:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: w, x, y, z

    .text
    .globl gemver
    .type gemver,@function
gemver:
    # Save callee-saved registers we are going to use.
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # at this point rsp = entry_rsp - 48
    # stack args (relative to current rsp):
    #   w at [rsp+56], x at [rsp+64], y at [rsp+72], z at [rsp+80]

    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # A
    mov     %rdx, %r14          # u1
    mov     %rcx, %r15          # v1
    mov     %r8,  %rbx          # u2
    mov     %r9,  %rbp          # v2
    mov     56(%rsp), %r10      # w
    mov     64(%rsp), %r11      # x
    mov     72(%rsp), %rdi      # y
    mov     80(%rsp), %rsi      # z

    movaps  %xmm0, %xmm8        # alpha
    movaps  %xmm1, %xmm9        # beta

    # Allocate a temporary array of n doubles on the stack (rounded to 16 bytes).
    mov     %r12, %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r8           # temp pointer

    # ---------------------------------------------------------------
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # ---------------------------------------------------------------
    xor     %rdx, %rdx          # i = 0
.L1_outer:
    cmp     %r12, %rdx
    jge     .L1_outer_end

    mov     %rdx, %rax
    imul    %r12, %rax          # i*n
    lea     (%r13,%rax,8), %r9  # r9 = &A[i*n]

    movsd   (%r14,%rdx,8), %xmm2   # u1[i]
    movsd   (%rbx,%rdx,8), %xmm3   # u2[i]

    xor     %rcx, %rcx          # j = 0
.L1_inner:
    cmp     %r12, %rcx
    jge     .L1_inner_end

    movsd   (%r15,%rcx,8), %xmm4    # v1[j]
    mulsd   %xmm2, %xmm4            # u1[i]*v1[j]
    movsd   (%rbp,%rcx,8), %xmm5    # v2[j]
    mulsd   %xmm3, %xmm5            # u2[i]*v2[j]
    addsd   %xmm5, %xmm4
    movsd   (%r9,%rcx,8), %xmm6     # A[i*n+j]
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%r9,%rcx,8)

    inc     %rcx
    jmp     .L1_inner
.L1_inner_end:

    inc     %rdx
    jmp     .L1_outer
.L1_outer_end:

    # ---------------------------------------------------------------
    # Step 2a: temp[j] = sum_i A[i*n+j]*y[i]   (zero temp first)
    # ---------------------------------------------------------------
    xorpd   %xmm0, %xmm0
    xor     %rcx, %rcx
.L2_zero:
    cmp     %r12, %rcx
    jge     .L2_zero_end
    movsd   %xmm0, (%r8,%rcx,8)
    inc     %rcx
    jmp     .L2_zero
.L2_zero_end:

    xor     %rdx, %rdx          # i = 0
.L2_outer:
    cmp     %r12, %rdx
    jge     .L2_outer_end

    mov     %rdx, %rax
    imul    %r12, %rax          # i*n
    lea     (%r13,%rax,8), %r9  # r9 = &A[i*n]

    movsd   (%rdi,%rdx,8), %xmm2   # y[i]

    xor     %rcx, %rcx          # j = 0
.L2_inner:
    cmp     %r12, %rcx
    jge     .L2_inner_end

    movsd   (%r9,%rcx,8), %xmm3     # A[i*n+j]
    mulsd   %xmm2, %xmm3            # A[i*n+j]*y[i]
    movsd   (%r8,%rcx,8), %xmm4     # temp[j]
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r8,%rcx,8)

    inc     %rcx
    jmp     .L2_inner
.L2_inner_end:

    inc     %rdx
    jmp     .L2_outer
.L2_outer_end:

    # ---------------------------------------------------------------
    # Step 2b: x[j] = x[j] + beta*temp[j] + z[j]
    # ---------------------------------------------------------------
    xor     %rcx, %rcx          # j = 0
.L2_final:
    cmp     %r12, %rcx
    jge     .L2_final_end

    movsd   (%r8,%rcx,8), %xmm2     # temp[j]
    mulsd   %xmm9, %xmm2            # beta*temp[j]
    movsd   (%r11,%rcx,8), %xmm3    # x[j]
    addsd   %xmm2, %xmm3
    movsd   (%rsi,%rcx,8), %xmm4    # z[j]
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r11,%rcx,8)

    inc     %rcx
    jmp     .L2_final
.L2_final_end:

    # ---------------------------------------------------------------
    # Step 3: w[i] = w[i] + alpha * sum_j A[i*n+j]*x[j]
    # ---------------------------------------------------------------
    xor     %rdx, %rdx          # i = 0
.L3_outer:
    cmp     %r12, %rdx
    jge     .L3_outer_end

    mov     %rdx, %rax
    imul    %r12, %rax          # i*n
    lea     (%r13,%rax,8), %r9  # r9 = &A[i*n]

    xorpd   %xmm2, %xmm2        # sum = 0

    xor     %rcx, %rcx          # j = 0
.L3_inner:
    cmp     %r12, %rcx
    jge     .L3_inner_end

    movsd   (%r9,%rcx,8), %xmm3     # A[i*n+j]
    movsd   (%r11,%rcx,8), %xmm4    # x[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    inc     %rcx
    jmp     .L3_inner
.L3_inner_end:

    mulsd   %xmm8, %xmm2            # alpha*sum
    movsd   (%r10,%rdx,8), %xmm3    # w[i]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%rdx,8)

    inc     %rdx
    jmp     .L3_outer
.L3_outer_end:

    # ---------------------------------------------------------------
    # Epilogue: deallocate temp array, restore registers, return.
    # ---------------------------------------------------------------
    mov     %r12, %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    add     %rax, %rsp

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size gemver, .-gemver
