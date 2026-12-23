.section .text
.globl cholesky
.type cholesky, @function

cholesky:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument setup: rdi = n, rsi = A
    movq    %rdi, %r15                   # r15 = n
    movq    %rsi, %r14                   # r14 = A (base pointer)
    movq    %r15, %r13                   # r13 = n
    shlq    $3, %r13                     # r13 = stride = n * 8 (bytes per row)

    # Initialize row_k pointer (rdi) to first row
    movq    %r14, %rdi                   # rdi = row_k = A
    xorq    %rbx, %rbx                   # rbx = k = 0

.L_k_loop:
    cmpq    %r15, %rbx
    jge     .L_success                   # if k >= n, done

    # Initialize j-loop: j=0, row_j = A (row 0)
    xorq    %r12, %r12                   # r12 = j = 0
    movq    %r14, %rsi                   # rsi = row_j = A

.L_j_loop:
    cmpq    %rbx, %r12
    jge     .L_diag                      # if j >= k, go to diagonal

    # Compute L[k,j] = (A[k,j] - sum_{s=0}^{j-1} L[k,s]L[j,s]) / L[j,j]
    # rdi = row_k, rsi = row_j, r12 = j (length)
    # Scalar dot product of length r12
    vxorpd  %xmm0, %xmm0, %xmm0          # Clear accumulator (sum)
    xorq    %rcx, %rcx                   # rcx = s = 0
    testq   %r12, %r12
    jz      .L_dot_done_off              # Skip if j == 0

.L_dot_scalar_off:
    vmovsd  (%rdi,%rcx,8), %xmm1         # Load L[k, s]
    vmulsd  (%rsi,%rcx,8), %xmm1, %xmm1  # Multiply by L[j, s]
    vaddsd  %xmm1, %xmm0, %xmm0          # Accumulate
    incq    %rcx
    cmpq    %rcx, %r12
    jl      .L_dot_scalar_off

.L_dot_done_off:
    # Load A[k,j] and L[j,j]
    vmovsd  (%rdi,%r12,8), %xmm1         # xmm1 = A[k,j]
    vmovsd  (%rsi,%r12,8), %xmm2         # xmm2 = L[j,j]

    vsubsd  %xmm0, %xmm1, %xmm0          # xmm0 = A[k,j] - sum
    vdivsd  %xmm2, %xmm0, %xmm0          # xmm0 = (A[k,j] - sum) / L[j,j]
    vmovsd  %xmm0, (%rdi,%r12,8)         # Store L[k,j]

    incq    %r12                         # j++
    addq    %r13, %rsi                   # row_j += stride
    jmp     .L_j_loop

.L_diag:
    # Compute L[k,k] = sqrt(A[k,k] - sum_{s=0}^{k-1} L[k,s]^2)
    # r12 == rbx == k. rdi = row_k.
    # Scalar dot product of length r12 (which is k)
    vxorpd  %xmm0, %xmm0, %xmm0          # Clear accumulator
    xorq    %rcx, %rcx                   # rcx = s = 0
    testq    %r12, %r12
    jz      .L_dot_done_diag             # Skip if k == 0

.L_dot_scalar_diag:
    vmovsd  (%rdi,%rcx,8), %xmm1         # Load L[k, s]
    vmulsd  %xmm1, %xmm1, %xmm1          # Square
    vaddsd  %xmm1, %xmm0, %xmm0          # Accumulate
    incq    %rcx
    cmpq    %rcx, %r12
    jl      .L_dot_scalar_diag

.L_dot_done_diag:
    # Load A[k,k]
    vmovsd  (%rdi,%rbx,8), %xmm1         # xmm1 = A[k,k]
    vsubsd  %xmm0, %xmm1, %xmm0          # xmm0 = A[k,k] - sum

    # Check positive definiteness: val > 0?
    vxorpd  %xmm3, %xmm3, %xmm3          # xmm3 = 0.0
    vucomisd %xmm0, %xmm3                # Compare 0.0 (xmm3) with val (xmm0)
    jp      .L_fail                      # Unordered (NaN) -> fail
    jb      .L_continue                  # CF=1 means 0 < val (val > 0) -> continue

.L_fail:
    # Not positive definite at step k. Return k+1.
    leaq    1(%rbx), %rax
    jmp     .L_exit

.L_continue:
    vsqrtsd %xmm0, %xmm0, %xmm0          # xmm0 = sqrt(val)
    vmovsd  %xmm0, (%rdi,%rbx,8)         # Store L[k,k]

    incq    %rbx                         # k++
    addq    %r13, %rdi                   # row_k += stride
    jmp     .L_k_loop

.L_success:
    xorq    %rax, %rax                   # Return 0

.L_exit:
    vzeroupper                           # Clean AVX/SSE transition state
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size cholesky, .-cholesky
