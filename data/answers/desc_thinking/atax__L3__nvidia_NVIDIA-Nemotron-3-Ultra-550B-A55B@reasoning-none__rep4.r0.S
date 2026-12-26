#include <immintrin.h>
#include <stdint.h>

.globl atax
.type atax, @function
atax:
    # RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = x
    movq    %r8, %rbp         # rbp = y
    movq    %r9, %rbx         # rbx = tmp

    # Initialize y[0..n-1] = 0
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %rcx
    shrq    $3, %rcx
    testq   %rcx, %rcx
    jz      2f
1:  vmovapd %ymm0, (%rbp)
    addq    $32, %rbp
    decq    %rcx
    jnz     1b
2:  andq    $7, %r13
    testq   %r13, %r13
    jz      3f
    movq    %r13, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0
4:  vmovsd  %xmm0, (%rbp)
    addq    $8, %rbp
    decq    %rcx
    jnz     4b
3:
    # Restore y pointer
    movq    %r8, %rbp

    # Zero tmp[0..m-1]
    movq    %r12, %rcx
    shrq    $3, %rcx
    testq   %rcx, %rcx
    jz      6f
5:  vmovapd %ymm0, (%rbx)
    addq    $32, %rbx
    decq    %rcx
    jnz     5b
6:  movq    %r12, %rcx
    andq    $7, %rcx
    testq   %rcx, %rcx
    jz      7f
    vxorpd  %xmm0, %xmm0, %xmm0
8:  vmovsd  %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %rcx
    jnz     8b
7:
    # Restore tmp pointer
    movq    %r9, %rbx

    # tmp = A * x
    # r12 = m, r13 = n, r14 = A, r15 = x, rbx = tmp
    xorq    %rax, %rax                # row index i = 0
.L_outer_loop:
    cmpq    %r12, %rax
    jge     .L_outer_done

    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = sum (4 doubles)
    vxorpd  %ymm2, %ymm2, %ymm2       # ymm2 = sum (4 doubles)
    xorq    %rdx, %rdx                # col index j = 0

    # Vectorized inner loop (4 doubles per iteration, 2 accumulators)
.L_inner_vec:
    leaq    (%rdx, %rdx, 4), %rcx     # rcx = j*8 (bytes)
    movq    %r13, %rsi
    subq    %rdx, %rsi
    cmpq    $4, %rsi
    jl      .L_inner_vec_done

    vmovupd (%r14, %rax, 8), %ymm3    # load A[i, j..j+3] - WRONG! A is row-major, row i starts at A + i*n
    # Correct address: A + i*n + j
    leaq    (%r14, %rax, 8), %rdi     # rdi = A + i*8 (WRONG, need *n)
    # Fix: compute row base
    movq    %rax, %rdi
    imulq   %r13, %rdi                # rdi = i * n
    leaq    (%r14, %rdi, 8), %rdi     # rdi = A + i*n*8 = row i base
    vmovupd (%rdi, %rdx, 8), %ymm3    # load A[i, j..j+3]
    vmovupd (%r15, %rdx, 8), %ymm4    # load x[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    vmovupd 32(%rdi, %rdx, 8), %ymm3  # load A[i, j+4..j+7]
    vmovupd 32(%r15, %rdx, 8), %ymm4  # load x[j+4..j+7]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $8, %rdx
    cmpq    %r13, %rdx
    jl      .L_inner_vec

.L_inner_vec_done:
    # Horizontal sum of ymm1 and ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Scalar remainder
    movq    %r13, %rcx
    andq    $7, %rcx          # n % 8? Wait, we processed 8 per iter (2x4)
    # Actually, inner_vec loop processes 8 elements per iteration (j+=8).
    # Remainder is n % 8.
    movq    %r13, %rsi
    subq    %rdx, %rsi        # remaining elements
    testq   %rsi, %rsi
    jz      .L_store_tmp

    # Compute row base again
    movq    %rax, %rdi
    imulq   %r13, %rdi
    leaq    (%r14, %rdi, 8), %rdi

.L_inner_scalar:
    vmovsd  (%rdi, %rdx, 8), %xmm2
    vmovsd  (%r15, %rdx, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rdx
    decq    %rsi
    jnz     .L_inner_scalar

.L_store_tmp:
    vmovsd  %xmm1, (%rbx, %rax, 8)

    incq    %rax
    jmp     .L_outer_loop

.L_outer_done:

    # Now y = A^T * tmp
    # rbp = y (output), rbx = tmp, r14 = A, r13 = n, r12 = m
    # y[j] = sum_i A[i*n + j] * tmp[i]
    # Loop over j (columns)
    xorq    %rax, %rax                # j = 0
.L_outer_loop2:
    cmpq    %r13, %rax
    jge     .L_outer_done2

    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rdx, %rdx                # i = 0

    # Vectorized over i (rows), step 4? But A is row-major, so A[i*n + j] for fixed j, varying i is strided.
    # Strided access is bad for vectorization.
    # Better: Loop over i in outer, accumulate into y.
    # Wait, the algorithm is y = A^T * (A * x).
    # We computed tmp = A*x.
    # Now y = A^T * tmp.
    # y_j = sum_i A_ij * tmp_i.
    # For each i, tmp_i is scalar. We can do: for each i, y += tmp_i * A[i,:].
    # This is a SAXPY-like operation on rows of A.
    # This is much better for memory access (streaming through A rows).

    # Let's restart the second phase with better algorithm.
    # y is already zeroed.
    # For i = 0 to m-1:
    #   t = tmp[i]
    #   y[0:n] += t * A[i, 0:n]
    # This is exactly what we should do.

    jmp     .L_phase2_start

# --- Phase 2: y += tmp[i] * A[i,:] ---
.L_phase2_start:
    # y is zeroed at rbp (r8)
    # tmp at rbx (r9)
    # A at r14
    # m in r12, n in r13
    xorq    %rax, %rax        # i = 0
.L_p2_outer:
    cmpq    %r12, %rax
    jge     .L_p2_done

    vmovsd  (%rbx, %rax, 8), %xmm0      # load tmp[i]
    vbroadcastsd %xmm0, %ymm0           # broadcast to ymm0 (4 copies)
    vbroadcastsd %xmm0, %ymm1           # ymm1 also

    # Row base: A + i*n
    movq    %rax, %rdi
    imulq   %r13, %rdi
    leaq    (%r14, %rdi, 8), %rdi       # rdi = &A[i,0]

    xorq    %rdx, %rdx        # j = 0
.L_p2_inner_vec:
    movq    %r13, %rsi
    subq    %rdx, %rsi
    cmpq    $8, %rsi
    jl      .L_p2_inner_vec_done

    vmovupd (%rdi, %rdx, 8), %ymm2      # load A[i, j..j+3]
    vmovupd 32(%rdi, %rdx, 8), %ymm3    # load A[i, j+4..j+7]
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rbp, %rdx, 8), %ymm2, %ymm2
    vaddpd  32(%rbp, %rdx, 8), %ymm3, %ymm3
    vmovupd %ymm2, (%rbp, %rdx, 8)
    vmovupd %ymm3, 32(%rbp, %rdx, 8)

    addq    $8, %rdx
    jmp     .L_p2_inner_vec

.L_p2_inner_vec_done:
    movq    %r13, %rsi
    subq    %rdx, %rsi
    testq   %rsi, %rsi
    jz      .L_p2_next_i

.L_p2_inner_scalar:
    vmovsd  (%rdi, %rdx, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%rbp, %rdx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp, %rdx, 8)
    incq    %rdx
    decq    %rsi
    jnz     .L_p2_inner_scalar

.L_p2_next_i:
    incq    %rax
    jmp     .L_p2_outer

.L_p2_done:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
