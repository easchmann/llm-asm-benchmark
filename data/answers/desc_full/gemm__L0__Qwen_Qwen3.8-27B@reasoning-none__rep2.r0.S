    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8 = A
    # %r9 = B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save xmm0 (alpha) and xmm1 (beta) to memory since we'll clobber XMM registers
    # Use stack slots
    subq    $32, %rsp
    movaps  %xmm0, 0(%rsp)   # alpha
    movaps  %xmm1, 16(%rsp)  # beta

    # Load sizes
    movq    %rdi, %r14      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r15      # nk
    movq    %rcx, %r12      # C
    movq    %r8, %rbx       # A
    movq    %r9, %r11       # B (but r11 is caller-saved, let's use another)
    # Actually, let me use a different register for B
    movq    %r9, %r11       # B pointer (r11 is caller-saved but we're in our function)
    # Wait, I should save/restore or use callee-saved. Let me rethink.
    # r11 is caller-saved. I'll just use it since I don't need to preserve it.

    # If ni == 0 or nj == 0 or nk == 0, just return
    # But problem says ni, nj, nk >= 1, so we can skip this check.
    # Actually let's be safe anyway? The problem states they are at least 1, so skip.

    # Outer loop: for i in 0..ni-1
    # We'll use %rax as the loop counter for i
    xorq    %rax, %rax
    # rax = i

.Louter:
    # Multiply C[i*nj + j] by beta for all j
    # C + i * nj
    # Current C row start: r12 + rax * r13
    movq    %rax, %rcx
    imulq   %r13, %rcx          # rcx = i * nj
    leaq    (%r12, %rcx), %rcx # rcx = &C[i*nj]

    # Multiply each element of C[i*nj .. i*nj+nj-1] by beta
    # Loop over j from 0 to nj-1
    xorq    %rdx, %rdx          # j
.Lbeta_loop:
    cmpl    %r13, %rdx
    jge     .Lbeta_done
    # C[i*nj + j] *= beta
    movsd   0(%rcx, %rdx, 8), %xmm2
    mulsd   16(%rsp), %xmm2     # beta
    movsd   %xmm2, 0(%rcx, %rdx, 8)
    addq    $1, %rdx
    jmp     .Lbeta_loop
.Lbeta_done:

    # Now do the inner loops: for k in 0..nk-1, for j in 0..nj-1:
    # C[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]

    # A row start for this i: A + i * nk
    # B is nk x nj

    xorq    %rdx, %rdx          # k = 0
.Lk_loop:
    cmpl    %r15, %rdx
    jge     .Lk_done

    # a_val = A[i*nk + k]
    # A + i*nk + k = rbx + rax*r15 + rdx
    movq    %rax, %rcx
    imulq   %r15, %rcx          # rcx = i * nk
    leaq    (%rbx, %rcx, 1), %rcx  # rcx = &A[i*nk]
    movsd   (%rcx, %rdx, 8), %xmm0  # xmm0 = A[i*nk+k]

    # B row start for this k: B + k * nj
    # B + k*nj = r11 + rdx*r13
    movq    %rdx, %rcx
    imulq   %r13, %rcx          # rcx = k * nj
    leaq    (%r11, %rcx), %rcx  # rcx = &B[k*nj]

    # For each j in 0..nj-1:
    #   b_val = B[k*nj + j]
    #   C[i*nj + j] += alpha * a_val * b_val
    xorq    %rdi, %rdi          # j = 0
    # C row start: r12 + i*nj
    # Compute C row base
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%r12, %rcx), %rcx  # rcx = &C[i*nj]
    # But we need to keep the B row pointer too. Let me use different registers.
    # Let me redo: use r10 for C row base, and keep B row in another register.

    # Actually let me restructure. Let me use:
    # r8 = A, r9 = B (but r9 is the arg, we moved it to r11)
    # Let me just be careful.

    # C row base for this i
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%r12, %rcx), %r10  # r10 = &C[i*nj]

    # B row base for this k
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    leaq    (%r11, %rcx), %r8   # r8 = &B[k*nj]  (overwriting A pointer! bad)

    # I messed up. Let me save A pointer properly.
    # A is in rbx. I should not overwrite rbx.
    # Let me use different registers.

    # Let me restart the register usage more carefully.
    # Callee-saved: rbx, r12-r15
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # I've saved rbx, r12, r13, r14, r15.
    # r12 = C, r13 = nj, r14 = ni, r15 = nk, rbx = A
    # B is in r11 (caller-saved, that's fine)
    # alpha at 0(%rsp), beta at 16(%rsp)

    # For the inner j loop, I need:
    # - C row pointer: let's compute it once per i
    # - B row pointer: compute once per k
    # - a_val: scalar for this k
    # - j loop counter

    # Let me use r10 for C row base and r8 for B row base.
    # r8 is caller-saved, that's fine.

    # C row base
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%r12, %rcx), %r10  # r10 = C + i*nj

    # B row base for current k
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    leaq    (%r11, %rcx), %r8   # r8 = B + k*nj

    # a_val = A[i*nk + k]
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%rbx, %rcx, 1), %rcx
    movsd   (%rcx, %rdx, 8), %xmm0

    # j loop
    xorq    %rdi, %rdi
.Lj_loop:
    cmpl    %r13, %rdi
    jge     .Lj_done
    # b_val = B[k*nj + j] = r8 + rdi*8
    movsd   (%r8, %rdi, 8), %xmm1
    # prod = a_val * b_val
    mulsd   %xmm0, %xmm1        # xmm1 = a_val * b_val
    # prod *= alpha
    mulsd   0(%rsp), %xmm1      # xmm1 = alpha * a_val * b_val
    # C[i*nj+j] += prod
    addsd   %xmm1, 0(%r10, %rdi, 8)
    addq    $1, %rdi
    jmp     .Lj_loop
.Lj_done:

    # Next k
    addq    $1, %rdx
    jmp     .Lk_loop
.Lk_done:

    # Next i
    addq    $1, %rax
    cmpl    %r14, %rax
    jl      .Louter

    # Done
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
