# void trmm(long m, long n, double alpha, const double *A, double *B)
# 
# Calling convention (System V x86-64):
#   %rdi = m
#   %rsi = n
#   %xmm0 = alpha
#   %rdx = A
#   %rcx = B
#
# A is m x m, unit lower triangular (row-major)
# B is m x n (row-major)
#
# For each i in [0, m):
#   For each j in [0, n):
#     For k in (i, m):
#       B[i*n+j] += A[k*m+i] * B[k*n+j]
#     B[i*n+j] *= alpha

.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha in a register we can keep (xmm0 is clobbered by calls, but we don't call)
    # Actually, let's save alpha in a general-purpose way or keep in xmm0.
    # We'll save alpha to stack or use a persistent xmm.
    # Let's save alpha to %xmm1 for now, but we need to be careful.
    # Actually, let me save all arguments and work from there.

    movq    %rdi, -8(%rsp)      # save m
    movq    %rsi, -16(%rsp)     # save n
    movq    %rdx, -24(%rsp)     # save A
    movq    %rcx, -32(%rsp)     # save B
    movsd   %xmm0, -40(%rsp)    # save alpha

    movq    -8(%rsp), %rbx      # rbx = m
    movq    -16(%rsp), %r12     # r12 = n
    movq    -24(%rsp), %r13     # r13 = A
    movq    -32(%rsp), %r14     # r14 = B
    movsd   -40(%rsp), %xmm15   # xmm15 = alpha

    # Outer loop: i from 0 to m-1
    xorq    %rax, %rax          # rax = i = 0

.outer_loop:
    cmpq    %rax, %rbx          # if i >= m, exit
    jge     .done

    # For this i, process all j from 0 to n-1
    # We'll use a j-loop inner to n
    xorq    %rcx, %rcx          # rcx = j = 0

    # Pointer to row i of B
    # B + i * n
    movq    %r12, %r8
    imulq   %rax, %r8           # r8 = i * n
    leaq    (%r14,%r8,8), %r9  # r9 = &B[i*n]

    # Pointer to column i of A (for k > i)
    # A[k*m + i] where k goes from i+1 to m-1
    # So A[i*m + i + 1] is the first element: A[(i+1)*m + i]
    # Let's compute pointer to A[(i+1)*m + i]
    # Actually, we need A[k*m + i] for k = i+1, i+2, ..., m-1
    # A[(i+1)*m + i] = A + ((i+1)*m + i)*8
    # Let's compute the base offset for column i of A
    # Element (k, i) is at A + k*m + i
    # For k = i+1: offset = (i+1)*m + i
    # Let me just use indices directly in the inner loop

.j_loop:
    cmpq    %rcx, %r12          # if j >= n, exit j loop
    jge     .next_i

    # Now we need to compute for B[i*n + j]:
    #   val = B[i*n + j]
    #   for k = i+1 to m-1:
    #       val += A[k*m + i] * B[k*n + j]
    #   val *= alpha
    #   B[i*n + j] = val

    # Load initial B[i*n + j]
    # B[i*n + j] = r9 + j*8
    leaq    (%r9,%rcx,8), %r10
    movsd   (%r10), %xmm2       # xmm2 = B[i*n+j]

    # Inner k loop: k from i+1 to m-1
    movq    %rax, %r11
    addq    $1, %r11            # r11 = k = i+1

.k_loop:
    cmpq    %r11, %rbx          # if k >= m, exit
    jge     .k_done

    # Load A[k*m + i]
    # offset = k*m + i
    movq    %r11, %r8
    imulq   %rbx, %r8           # r8 = k * m
    addq    %rax, %r8           # r8 = k*m + i
    leaq    (%r13,%r8,8), %r10
    movsd   (%r10), %xmm3       # xmm3 = A[k*m + i]

    # Load B[k*n + j]
    # offset = k*n + j
    movq    %r11, %r8
    imulq   %r12, %r8           # r8 = k * n
    addq    %rcx, %r8           # r8 = k*n + j
    leaq    (%r14,%r8,8), %r10
    movsd   (%r10), %xmm4       # xmm4 = B[k*n + j]

    # xmm2 += xmm3 * xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r11
    jmp     .k_loop

.k_done:
    # xmm2 *= alpha (xmm15)
    mulsd   %xmm15, %xmm2

    # Store back to B[i*n + j]
    leaq    (%r9,%rcx,8), %r10
    movsd   %xmm2, (%r10)

    incq    %rcx
    jmp     .j_loop

.next_i:
    incq    %rax
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm

.section .note.GNU-stack,"",@progbits
