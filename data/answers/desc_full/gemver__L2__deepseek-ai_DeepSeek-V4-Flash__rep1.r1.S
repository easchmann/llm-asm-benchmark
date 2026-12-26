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
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z at 8(%rbp), 16(%rbp), 24(%rbp), 32(%rbp)

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    # Save arguments
    mov     %rdi, %r15          # n
    mov     %rsi, %rbx          # A
    mov     %rdx, %r12          # u1
    mov     %rcx, %r13          # v1
    mov     %r8,  %r14          # u2
    mov     %r9,  (%rsp)        # v2 pointer

    # Load w, x, y, z from stack and save pointers
    mov     16(%rbp), %rax      # w
    mov     %rax, 8(%rsp)
    mov     24(%rbp), %rax      # x
    mov     %rax, 16(%rsp)
    mov     32(%rbp), %rax      # y
    mov     %rax, 24(%rsp)
    mov     40(%rbp), %rax      # z
    mov     %rax, 32(%rsp)

    movsd   %xmm0, 40(%rsp)     # save alpha
    movsd   %xmm1, 48(%rsp)     # save beta

    # Step 1: A = A + u1*v1^T + u2*v2^T
    # For i in 0..n-1:
    #   for j in 0..n-1:
    #     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    xor     %r10, %r10          # i = 0
.L1_outer:
    cmp     %r15, %r10
    jge     .L1_done

    # Load u1[i], u2[i]
    movsd   (%r12,%r10,8), %xmm0   # u1[i]
    movsd   (%r14,%r10,8), %xmm1   # u2[i]

    # Compute row offset = i*n*8
    mov     %r10, %rax
    imul    %r15, %rax
    shl     $3, %rax
    add     %rbx, %rax          # row_ptr = A + i*n*8

    # For j = 0..n-1
    xor     %rcx, %rcx          # j = 0
.L1_inner:
    cmp     %r15, %rcx
    jge     .L1_next_i

    movsd   (%r13,%rcx,8), %xmm2    # v1[j]
    movsd   (%r9,%rcx,8), %xmm3     # v2[j]

    mulsd   %xmm0, %xmm2        # u1[i]*v1[j]
    mulsd   %xmm1, %xmm3        # u2[i]*v2[j]
    addsd   %xmm3, %xmm2        # sum

    movsd   (%rax,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3        # A[i,j] + sum
    movsd   %xmm3, (%rax,%rcx,8)

    inc     %rcx
    jmp     .L1_inner

.L1_next_i:
    inc     %r10
    jmp     .L1_outer

.L1_done:

    # Step 2: x = x + beta * (A^T * y) + z
    # x[i] += beta * sum_j A[j,i]*y[j] + z[i]
    xor     %r10, %r10          # i = 0
.L2_outer:
    cmp     %r15, %r10
    jge     .L2_done

    xorpd   %xmm6, %xmm6        # sum = 0.0

    xor     %rcx, %rcx          # j = 0
.L2_inner:
    cmp     %r15, %rcx
    jge     .L2_next_i

    # Address of A[j*n + i]
    mov     %rcx, %rax
    imul    %r15, %rax
    add     %r10, %rax
    shl     $3, %rax
    add     %rbx, %rax          # &A[j*n + i]

    movsd   (%rax), %xmm0       # A[j*n+i]
    mov     24(%rsp), %rax      # y pointer
    movsd   (%rax,%rcx,8), %xmm1 # y[j]
    mulsd   %xmm1, %xmm0        # A[j,i]*y[j]
    addsd   %xmm0, %xmm6        # sum += 

    inc     %rcx
    jmp     .L2_inner

.L2_next_i:
    movsd   48(%rsp), %xmm7     # beta
    mulsd   %xmm7, %xmm6        # beta * sum

    # x[i] = x[i] + beta*sum + z[i]
    mov     16(%rbp), %rax      # x pointer
    movsd   (%rax,%r10,8), %xmm0 # x[i]
    addsd   %xmm0, %xmm6

    mov     32(%rsp), %rax      # z pointer
    movsd   (%rax,%r10,8), %xmm0
    addsd   %xmm0, %xmm6

    mov     16(%rbp), %rax      # x pointer again
    movsd   %xmm6, (%rax,%r10,8) # store back

    inc     %r10
    jmp     .L2_outer

.L2_done:

    # Step 3: w = w + alpha * (A * x)
    # w[i] += alpha * sum_j A[i,j]*x[j]
    xor     %r10, %r10          # i = 0
.L3_outer:
    cmp     %r15, %r10
    jge     .L3_done

    xorpd   %xmm6, %xmm6        # sum = 0.0

    xor     %rcx, %rcx          # j = 0
.L3_inner:
    cmp     %r15, %rcx
    jge     .L3_next_i

    # A[i*n + j]
    mov     %r10, %rax
    imul    %r15, %rax
    add     %rcx, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   (%rax), %xmm0       # A[i,j]

    mov     16(%rbp), %rax      # x pointer
    movsd   (%rax,%rcx,8), %xmm1 # x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6

    inc     %rcx
    jmp     .L3_inner

.L3_next_i:
    movsd   40(%rsp), %xmm7     # alpha
    mulsd   %xmm7, %xmm6        # alpha * sum

    mov     8(%rsp), %rax       # w pointer
    movsd   (%rax,%r10,8), %xmm0
    addsd   %xmm0, %xmm6
    movsd   %xmm6, (%rax,%r10,8)

    inc     %r10
    jmp     .L3_outer

.L3_done:

    # Restore registers and return
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
