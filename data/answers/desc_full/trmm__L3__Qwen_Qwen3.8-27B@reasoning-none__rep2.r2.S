# x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Compute B := alpha * A^T * B
# A is m x m unit lower triangular (row-major)
# B is m x n (row-major)
#
# A^T is unit upper triangular: (A^T)[i][j] = A[j][i] for j >= i
# (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V ABI argument passing:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A (const double *)
    # %rcx = B (double *)
    
    # Save callee-saved registers
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Map arguments to working registers
    mov  %rdi, %r12      # r12 = m
    mov  %rsi, %r13      # r13 = n
    mov  %rdx, %r14      # r14 = A pointer
    mov  %rcx, %r15      # r15 = B pointer

    # Save alpha to a dedicated stack slot
    # After pushes, rsp points to r15 slot
    # Let's use a fixed offset from rbp for safety
    movsd %xmm0, -8(%rbp)   # Store alpha at [rbp-8]

    # Loop: i from 0 to m-1
    mov  $0, %rax            # rax = i

.Loop_i:
    cmp  %rax, %r12
    jge  .Done_i

    # For this i, compute the result for all j
    # We need to compute: new_B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    
    # Pre-compute some things
    # For a given i, we need to sum over k from i to m-1
    # Let's iterate k from i to m-1, accumulating for all j simultaneously?
    # That would be more efficient but complex. Let's do a straightforward triple loop
    # but fix the logic issues from the previous version.
    
    # Actually, let's iterate j from 0 to n-1, and for each j, compute the sum.
    
    mov  $0, %rbx            # rbx = j

.Loop_j:
    cmp  %rbx, %r13
    jge  .Next_i

    # Initialize accumulator
    xorpd %xmm0, %xmm0       # xmm0 = 0.0 (accumulator for this j)

    # Inner loop: k from i to m-1
    mov  %rax, %rcx          # rcx = k = i

.Loop_k:
    cmp  %rcx, %r12
    jge  .Finish_j

    # Load A[k][i]: index = k * m + i
    # r12 = m, rax = i, rcx = k
    mov  %rcx, %r8
    imul %r12, %r8           # r8 = k * m
    add  %rax, %r8           # r8 = k * m + i
    lea  (%r14, %r8, 8), %r9 # r9 = &A[k][i]
    movsd (%r9), %xmm1       # xmm1 = A[k][i]

    # Load B[k][j]: index = k * n + j
    # r13 = n, rbx = j, rcx = k
    mov  %rcx, %r10
    imul %r13, %r10          # r10 = k * n
    add  %rbx, %r10          # r10 = k * n + j
    lea  (%r15, %r10, 8), %r11 # r11 = &B[k][j]
    movsd (%r11), %xmm2      # xmm2 = B[k][j]

    # Accumulate: acc += A[k][i] * B[k][j]
    mulsd %xmm1, %xmm2       # xmm2 = A[k][i] * B[k][j]
    addsd %xmm2, %xmm0       # xmm0 += xmm2

    add  $1, %rcx            # k++
    jmp  .Loop_k

.Finish_j:
    # Multiply by alpha
    movsd -8(%rbp), %xmm3    # xmm3 = alpha
    mulsd %xmm0, %xmm3       # xmm3 = alpha * acc

    # Store to B[i][j]: index = i * n + j
    mov  %rax, %r8
    imul %r13, %r8           # r8 = i * n
    add  %rbx, %r8           # r8 = i * n + j
    lea  (%r15, %r8, 8), %r9 # r9 = &B[i][j]
    movsd %xmm3, (%r9)       # B[i][j] = result

    add  $1, %rbx            # j++
    jmp  .Loop_j

.Next_i:
    add  $1, %rax            # i++
    jmp  .Loop_i

.Done_i:
    # Restore stack and registers
    leave
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
