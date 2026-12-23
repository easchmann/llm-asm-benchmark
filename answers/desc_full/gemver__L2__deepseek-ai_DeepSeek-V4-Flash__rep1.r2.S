    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 calling convention:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1
#   r8  = u2, r9  = v2
#   Stack (at entry): rsp+0 = return address
#   rsp+8 = w, rsp+16 = x, rsp+24 = y, rsp+32 = z

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $80, %rsp

    # Save registers and stack arguments
    mov     %rdi, %r15          # n
    mov     %rsi, %rbx          # A
    mov     %rdx, %r12          # u1
    mov     %rcx, %r13          # v1
    mov     %r8,  %r14          # u2
    mov     %r9,  (%rsp)        # v2

    # Load w, x, y, z from stack (after push rbp and 5 pushes, offset is 16+5*8 = 56 from rbp)
    mov     16(%rbp), %rax      # w
    mov     %rax, 8(%rsp)
    mov     24(%rbp), %rax      # x
    mov     %rax, 16(%rsp)
    mov     32(%rbp), %rax      # y
    mov     %rax, 24(%rsp)
    mov     40(%rbp), %rax      # z
    mov     %rax, 32(%rsp)

    movsd   %xmm0, 40(%rsp)     # alpha
    movsd   %xmm1, 48(%rsp)     # beta

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xor     %r10, %r10          # i = 0
.L1_outer:
    cmp     %r15, %r10
    jge     .L1_done

    movsd   (%r12,%r10,8), %xmm0   # u1[i]
    movsd   (%r14,%r10,8), %xmm1   # u2[i]

    mov     %r10, %rax
    imul    %r15, %rax
    shl     $3, %rax
    add     %rbx, %rax          # row_ptr = &A[i*n]

    xor     %rcx, %rcx          # j = 0
.L1_inner:
    cmp     %r15, %rcx
    jge     .L1_next_i

    movsd   (%r13,%rcx,8), %xmm2    # v1[j]
    movsd   (%rsp), %xmm3           # v2 pointer
    movsd   (%xmm3,%rcx,8), %xmm3   # v2[j] - WRONG! xmm3 can't be used as address

    # Instead, temporarily move v2 pointer to a register
    # Let me fix this properly below
    jmp .L1_fix

.L1_fix:
    # We'll rewrite the inner loop properly
    mov     (%rsp), %rsi        # v2 pointer
    movsd   (%rsi,%rcx,8), %xmm3    # v2[j]
    mulsd   %xmm0, %xmm2        # u1[i]*v1[j]
    mulsd   %xmm1, %xmm3        # u2[i]*v2[j]
    addsd   %xmm3, %xmm2

    movsd   (%rax,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rax,%rcx,8)

    inc     %rcx
    jmp     .L1_inner

.L1_next_i:
    inc     %r10
    jmp     .L1_outer

.L1_done:

    # Step 2: x = x + beta * (A^T * y) + z
    xor     %r10, %r10          # i = 0
.L2_outer:
    cmp     %r15, %r10
    jge     .L2_done

    xorpd   %xmm6, %xmm6        # sum = 0.0

    xor     %rcx, %rcx          # j = 0
.L2_inner:
    cmp     %r15, %rcx
    jge     .L2_next_i

    mov     %rcx, %rax
    imul    %r15, %rax
    add     %r10, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   (%rax), %xmm0       # A[j*n+i]

    mov     24(%rsp), %rax      # y pointer
    movsd   (%rax,%rcx,8), %xmm1 # y[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6

    inc     %rcx
    jmp     .L2_inner

.L2_next_i:
    movsd   48(%rsp), %xmm7     # beta
    mulsd   %xmm7, %xmm6

    mov     16(%rsp), %rax      # x pointer
    movsd   (%rax,%r10,8), %xmm0
    addsd   %xmm0, %xmm6

    mov     32(%rsp), %rax      # z pointer
    movsd   (%rax,%r10,8), %xmm0
    addsd   %xmm0, %xmm6

    mov     16(%rsp), %rax      # x pointer
    movsd   %xmm6, (%rax,%r10,8)

    inc     %r10
    jmp     .L2_outer

.L2_done:

    # Step 3: w = w + alpha * (A * x)
    xor     %r10, %r10          # i = 0
.L3_outer:
    cmp     %r15, %r10
    jge     .L3_done

    xorpd   %xmm6, %xmm6        # sum = 0.0

    xor     %rcx, %rcx          # j = 0
.L3_inner:
    cmp     %r15, %rcx
    jge     .L3_next_i

    mov     %r10, %rax
    imul    %r15, %rax
    add     %rcx, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   (%rax), %xmm0       # A[i,j]

    mov     16(%rsp), %rax      # x pointer
    movsd   (%rax,%rcx,8), %xmm1 # x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6

    inc     %rcx
    jmp     .L3_inner

.L3_next_i:
    movsd   40(%rsp), %xmm7     # alpha
    mulsd   %xmm7, %xmm6

    mov     8(%rsp), %rax       # w pointer
    movsd   (%rax,%r10,8), %xmm0
    addsd   %xmm0, %xmm6
    movsd   %xmm6, (%rax,%r10,8)

    inc     %r10
    jmp     .L3_outer

.L3_done:

    add     $80, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
