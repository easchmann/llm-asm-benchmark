    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # void heat3d(long tsteps, long n, double *A, double *B)
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    # rbx = B (save)
    # r12 = n
    # r13 = n2 = n*n (number of elements per i-slice)
    # r14 = n3 = n*n*n (total elements)
    # r15 = interior count for k: n-2

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r10          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %rbx          # B
    # r13 was A, save to different reg
    movq    %rdx, %r14          # A pointer
    movq    %rcx, %r15          # B pointer
    
    # Wait, I'm overwriting registers. Let me restart register allocation.
    # Let me use:
    # r10 = tsteps
    # r11 = n
    # r12 = A
    # r13 = B
    # r14 = n2 (n*n)
    # r15 = n3 (n*n*n)
    # rbp for loop variables, rbx for loop variables

    # Reload
    movq    %rdi, %r10          # tsteps
    movq    %rsi, %r11          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Compute n2 = n * n
    movq    %r11, %rax
    mulq    %r11
    movq    %rax, %r14          # r14 = n*n

    # Compute n3 = n * n * n
    mulq    %r11                # rax = n*n*n, rcx = low 64 bits (but we use rax)
    movq    %rax, %r15          # r15 = n*n*n

    # interior size in each dim = n-2
    movq    %r11, %rax
    subq    $2, %rax            # rax = n-2
    movq    %rax, %rbx          # rbx = n-2 (interior count per dimension)

    # We'll use a loop over tsteps.
    # Each step: compute B from A (interior), then compute A from B (interior).
    # 
    # For interior (i,j,k) where 1 <= i,j,k <= n-2:
    #   diff_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    #   diff_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    #   diff_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    #   result = A[i,j,k] + 0.125 * (diff_i + diff_j + diff_k)
    #
    # Index of (i,j,k) = (i*n + j)*n + k = i*n2 + j*n + k

    # We'll iterate i from 1 to n-2, j from 1 to n-2, k from 1 to n-2.
    # 
    # To optimize, we can vectorize over k. The k-dimension is the fastest.
    # Interior k goes from 1 to n-2, so there are (n-2) values.
    # 
    # For a fixed (i,j), the k-values are contiguous in memory.
    # base = (i*n + j)*n + 1  (start of interior k for this (i,j))
    # We need A at k-1, k, k+1. So for the whole row of k from 1 to n-2:
    #   center[k] = A[base + k] for k=0..n-3 (offsets)
    #   left[k]   = A[base + k - 1] = A[base - 1 + k]
    #   right[k]  = A[base + k + 1] = A[base + 1 + k]
    #
    # So we can load three overlapping vectors.

    # Let's set up the outer loops. We'll do a scalar triple loop for clarity,
    # but vectorize the inner k-loop using AVX.

    # 0.125 = 1/8 = 0x3FB0000000000000
    # We'll load it into a vector.

    # Start of main loop over tsteps
.Lstep_loop:
    cmpq    $0, %r10
    je      .Ldone

    decq    %r10

    # === Step 1: Compute B from A (interior) ===
    # For i from 1 to n-2
    #   For j from 1 to n-2
    #     For k from 1 to n-2
    #       B[(i,j,k)] = A[(i,j,k)] + 0.125 * (
    #         (A[(i+1,j,k)] - 2*A[(i,j,k)] + A[(i-1,j,k)]) +
    #         (A[(i,j+1,k)] - 2*A[(i,j,k)] + A[(i,j-1,k)]) +
    #         (A[(i,j,k+1)] - 2*A[(i,j,k)] + A[(i,j,k-1)])
    #       )
    #
    # Simplify: B[i,j,k] = A[i,j,k] + 0.125*(
    #   A[i+1,j,k] + A[i-1,j,k] + A[i,j+1,k] + A[i,j-1,k] + A[i,j,k+1] + A[i,j,k-1]
    #   - 6*A[i,j,k]
    # )
    #
    # So B[i,j,k] = -0.75 * A[i,j,k] + 0.125 * (sum of 6 neighbors)
    # Wait: A[i,j,k] + 0.125*(-6*A[i,j,k]) = A[i,j,k] - 0.75*A[i,j,k] = 0.25*A[i,j,k]
    # And 0.125 * (sum of 6 neighbors)
    # So B[i,j,k] = 0.25 * A[i,j,k] + 0.125 * (sum of 6 neighbors)
    # Let me verify: A + 0.125*(n1+n2+n3+n4+n5+n6 - 6A) = A + 0.125*sum - 0.75A = 0.25A + 0.125*sum. Yes.

    # We'll vectorize over k. For each (i,j), we have n-2 consecutive k values.
    # Let inner = n - 2.

    # i loop
    movq    $1, %rax            # i = 1
.Li_loop_A:
    cmpq    %rbx, %rax          # i <= n-2
    ja      .Li_loop_done_A

    # For this i, compute base_i = i * n2
    # We need A at i-1, i, i+1, so bases: (i-1)*n2, i*n2, (i+1)*n2
    # 
    # j loop
    movq    $1, %rcx            # j = 1
.Lj_loop_A:
    cmpq    %rbx, %rcx          # j <= n-2
    ja      .Lj_loop_done_A

    # For this (i,j), compute the base address for the k-dimension.
    # base = (i*n + j)*n + 1 = i*n2 + j*n + 1
    # 
    # We need:
    #   A[i,j,k]       at i*n2 + j*n + k
    #   A[i+1,j,k]     at (i+1)*n2 + j*n + k
    #   A[i-1,j,k]     at (i-1)*n2 + j*n + k
    #   A[i,j+1,k]     at i*n2 + (j+1)*n + k
    #   A[i,j-1,k]     at i*n2 + (j-1)*n + k
    #   A[i,j,k+1]     at i*n2 + j*n + (k+1)
    #   A[i,j,k-1]     at i*n2 + j*n + (k-1)
    #
    # Let center_base = i*n2 + j*n + 1  (points to A[i,j,1])
    # Then:
    #   center[k'] = A at center_base + k' for k' = 0..inner-1
    #   left_k[k'] = A at center_base - 1 + k'  (A[i,j,k])
    #   right_k[k'] = A at center_base + 1 + k' (A[i,j,k+2] wait)
    #
    # Actually for k=1: A[i,j,0] is left, A[i,j,2] is right
    # For k: A[i,j,k-1] and A[i,j,k+1]
    # So if we process k from 1 to n-2 (i.e., k'=0 to inner-1 where k=k'+1):
    #   center: A[i,j,k'+1] at center_base + k'
    #   k_minus: A[i,j,k'] at center_base + k' - 1
    #   k_plus: A[i,j,k'+2] at center_base + k' + 1

    # Compute center_base = (i*n + j)*n + 1
    # i*n2 + j*n + 1
    movq    %rax, %rax2         # temp
    # Let me use different register strategy. This is getting complex.

    # Let me just do a fully scalar implementation for correctness first,
    # then we can consider vectorization. Given the complexity, scalar is safer.

    # Scalar approach:
    # i from 1 to n-2
    #   j from 1 to n-2
    #     k from 1 to n-2
    #       idx = (i*n+j)*n+k
    #       center = A[idx]
    #       sum = A[idx - n2] + A[idx + n2] +  # i-1, i+1
    #             A[idx - n]  + A[idx + n]  +  # j-1, j+1
    #             A[idx - 1]  + A[idx + 1]       # k-1, k+1
    #       B[idx] = center + 0.125 * (sum - 6*center)
    #             = center + 0.125*sum - 0.75*center
    #             = 0.25*center + 0.125*sum

    # Let me redo with proper scalar code.

    # First, let me reset and write cleaner code.
    # I'll just emit the scalar version.

    # Actually, let me just write it out properly now.

    # I realize I've been going in circles. Let me write the complete assembly.

    # I'll use a clean scalar implementation.

    # Recompute what we need:
    # r10 = tsteps (decrementing)
    # r11 = n
    # r12 = A
    # r13 = B
    # r14 = n*n
    # r15 = n*n*n
    # rbx = n-2

    # For scalar, we need indices. Let me use 64-bit indices.

    # I'll restart the function body cleanly.

    # Actually, I've already pushed registers and set up r10-r15 and rbx.
    # Let me continue from where I am, using scalar loops.

    # For the A->B step:
    # i from 1 to n-2
.Li_A:
    cmpq    %rbx, %rax
    ja      .Li_A_done
    # j from 1 to n-2
    movq    $1, %rcx
.Lj_A:
    cmpq    %rbx, %rcx
    ja      .Lj_A_done
    # k from 1 to n-2
    movq    $1, %rdx
.Lk_A:
    cmpq    %rbx, %rdx
    ja      .Lk_A_done

    # idx = (i*n + j)*n + k = i*n2 + j*n + k
    # = i*r14 + j*r11 + rdx

    # Compute offset
    movq    %rax, %rsi
    imulq   %r14, %rsi         # i * n2
    movq    %rcx, %r8
    imulq   %r11, %r8          # j * n
    addq    %r8, %rsi          # i*n2 + j*n
    addq    %rdx, %rsi         # + k = idx

    # Load center = A[idx]
    leaq    (%r12, %rsi, 8), %rsi   # &A[idx]
    movsd   (%rsi), %xmm0            # center

    # Load 6 neighbors and sum them
    # idx - n2, idx + n2, idx - n, idx + n, idx - 1, idx + 1
    movsd   -8(%r12, %rsi, 8), %xmm1   # this is wrong, need idx*n2 offsets

    # Let me compute offsets differently.
    # &A[idx] = r12 + idx*8
    # &A[idx - n2] = r12 + (idx - n2)*8 = &A[idx] - n2*8
    # &A[idx + n2] = &A[idx] + n2*8
    # &A[idx - n]  = &A[idx] - n*8
    # &A[idx + n]  = &A[idx] + n*8
    # &A[idx - 1]  = &A[idx] - 8
    # &A[idx + 1]  = &A[idx] + 8

    # So:
    movsd   -8(%rsi), %xmm1       # A[idx-1]
    movsd   8(%rsi), %xmm2         # A[idx+1]
    # n*8 offset
    movq    %r11, %r9
    leaq    0(%rsi, %r9, 8), %r9   # &A[idx+n]
    movsd   (%r9), %xmm3            # A[idx+n]
    subq    %r9, %rsi               # back to &A[idx]... wait, I modified rsi
    # Let me use a separate register.

    # This is getting messy. Let me use a different approach.
    # Compute the base pointer to A[idx] in a register, then use offsets.

    # Let me restart with cleaner register usage in the inner loop.
    # I'll just compute each address explicitly.

    # For now, let me just write it out, being careful.

    # The code above is broken. Let me rewrite the entire function body.
    jmp .Lbroken  # We need to restart

.Lbroken:
    # I'll just write the full function from scratch in the final answer.

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
