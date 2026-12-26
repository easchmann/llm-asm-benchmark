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
    # Vectorized dot product (AVX2, 4 doubles per iter)
    vxorpd  %ymm0, %ymm0, %ymm0          # Clear vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3          # Clear scalar remainder accumulator
    xorq    %rcx, %rcx                   # rcx = s = 0
    testq   %r12, %r12
    jz      .L_dot_done_off              # Skip if j == 0

.L_dot_vec_off:
    # Process 4 elements at a time
    leaq    4(%rcx), %rdx
    cmpq    %r12, %rdx
    jg      .L_dot_scalar_off            # Remainder < 4, go scalar

    vmovupd (%rdi,%rcx,8), %ymm1         # Load 4 x L[k, s..s+3]
    vmovupd (%rsi,%rcx,8), %ymm2         # Load 4 x L[j, s..s+3]
    vmulpd  %ymm2, %ymm1, %ymm1          # Multiply
    vaddpd  %ymm1, %ymm0, %ymm0          # Accumulate
    addq    $4, %rcx
    jmp     .L_dot_vec_off

.L_dot_scalar_off:
    # Scalar remainder loop
    cmpq    %rcx, %r12
    jle     .L_dot_done_off
    vmovsd  (%rdi,%rcx,8), %xmm1         # Load L[k, s]
    vmulsd  (%rsi,%rcx,8), %xmm1, %xmm1  # Multiply by L[j, s]
    vaddsd  %xmm1, %xmm3, %xmm3          # Accumulate into scalar remainder
    incq    %rcx
    jmp     .L_dot_scalar_off

.L_dot_done_off:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1        # High 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0          # Add high to low (both doubles)
    vhaddpd %xmm0, %xmm0, %xmm0          # Horizontal add (sums both lanes)
    # Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0          # xmm0 now contains the dot product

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
    # Vectorized dot product of length k
    vxorpd  %ymm0, %ymm0, %ymm0          # Clear vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3          # Clear scalar remainder accumulator
    xorq    %rcx, %rcx                   # rcx = s = 0
    testq   %r12, %r12
    jz      .L_dot_done_diag             # Skip if k == 0

.L_dot_vec_diag:
    leaq    4(%rcx), %rdx
    cmpq    %r12, %rdx
    jg      .L_dot_scalar_diag

    vmovupd (%rdi,%rcx,8), %ymm1         # Load 4 x L[k, s..s+3]
    vmulpd  %ymm1, %ymm1, %ymm1          # Square
    vaddpd  %ymm1, %ymm0, %ymm0          # Accumulate
    addq    $4, %rcx
    jmp     .L_dot_vec_diag

.L_dot_scalar_diag:
    cmpq    %rcx, %r12
    jle     .L_dot_done_diag
    vmovsd  (%rdi,%rcx,8), %xmm1         # Load L[k, s]
    vmulsd  %xmm1, %xmm1, %xmm1          # Square
    vaddsd  %xmm1, %xmm3, %xmm3          # Accumulate into scalar remainder
    incq    %rcx
    jmp     .L_dot_scalar_diag

.L_dot_done_diag:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0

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
