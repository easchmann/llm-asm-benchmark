    .globl mm2
    .text

mm2:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load sizes
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Load pointers from stack
    # After 5 pushes (40 bytes), original args are at:
    # rsp+48 = tmp, rsp+56 = A, rsp+64 = B, rsp+72 = C, rsp+80 = D
    movq    48(%rsp), %rbx  # tmp
    movq    56(%rsp), %r11  # A
    movq    64(%rsp), %r10  # B
    movq    72(%rsp), %r9   # C
    movq    80(%rsp), %r8   # D

    # Load alpha and beta
    # They were in xmm0 and xmm1 on entry
    # We'll keep them there

    # ============================================
    # Phase 1: tmp = alpha * (A * B)
    # Scalar triple loop: i, j, k
    # ============================================

    xorl    %ecx, %ecx      # i = 0

.p1_i_loop:
    cmpq    %r12, %rcx
    jge     .p1_done        # i >= ni

    xorl    %edx, %edx      # j = 0

.p1_j_loop:
    cmpq    %r13, %rdx
    jge     .p1_next_i      # j >= nj

    # sum = 0.0
    xorpd   %xmm2, %xmm2

    xorl    %esi, %esi      # k = 0

.p1_k_loop:
    cmpq    %r14, %rsi
    jge     .p1_k_done      # k >= nk

    # Load A[i][k] = A[i*nk + k]
    # addr = r11 + (i * nk + k) * 8
    movq    %rcx, %r11
    imulq   %r14, %r11      # r11 = i * nk
    addq    %rsi, %r11      # r11 = i * nk + k
    leaq    (, %r11, 8), %r11   # r11 = (i*nk+k) * 8
    addq    %r11, %r11      # Wait, r11 already has (i*nk+k)*8
    # Let me redo this properly
    # r11 = (i * nk + k)
    # addr = r11_base + r11 * 8
    # Let's use a different approach: compute linear index then multiply
    # linear_A = i * nk + k
    # addr_A = A_ptr + linear_A * 8

    # Recompute properly:
    movq    %rcx, %r11
    imulq   %r14, %r11      # r11 = i * nk
    addq    %rsi, %r11      # r11 = i * nk + k (linear index in A)
    leaq    (%r11, 8), %r11  # r11 = linear_A * 8
    addq    %r11, %r11      # No, leaq (%r11, 8) gives r11*8
    # Actually leaq (, %r11, 8), %r11 gives r11*8
    # Let me use: movq %r11, %rax; shlq $3, %rax; addq r11_base, %rax
    # But r11_base is the original A pointer. I overwrote it.
    # I need to save A, B, C, D pointers separately.

    # Let me restart with cleaner register usage.
    # This is getting messy. Let me rewrite properly.

    .
    .
    .

# Let me completely rewrite this properly.

    .globl mm2
    .text

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save sizes
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Save pointers from stack
    # After 5 pushes: rsp + 40 was original rsp
    # Original arg locations:
    # rsp_orig + 0: return addr
    # rsp_orig + 8: 8th arg = tmp
    # rsp_orig + 16: 9th arg = A
    # rsp_orig + 24: 10th arg = B
    # rsp_orig + 32: 11th arg = C
    # rsp_orig + 40: 12th arg = D
    # After 5 pushes (40 bytes), rsp_new = rsp_orig - 40
    # So rsp_new + 40 = rsp_orig
    # rsp_new + 48 = tmp
    # rsp_new + 56 = A
    # rsp_new + 64 = B
    # rsp_new + 72 = C
    # rsp_new + 80 = D
    movq    48(%rsp), %rbx   # rbx = tmp
    movq    56(%rsp), %r12   # No, r12 is ni. Let me use different regs.

    # Let me use:
    # %r12 = ni, %r13 = nj, %r14 = nk, %r15 = nl
    # %rbx = tmp
    # %r11 = A, %r10 = B, %r9 = C, %r8 = D (all volatile, fine for short-term)

    movq    48(%rsp), %rbx   # tmp
    movq    56(%rsp), %r11   # A
    movq    64(%rsp), %r10   # B
    movq    72(%rsp), %r9    # C
    movq    80(%rsp), %r8    # D

    # Now:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rbx=tmp, r11=A, r10=B, r9=C, r8=D
    # xmm0=alpha, xmm1=beta

    # ============================================
    # Phase 1: tmp = alpha * (A * B)
    # ============================================
    xorl    %ecx, %ecx      # i

.p1_i:
    cmpq    %r12, %rcx
    jge     .p1_done

    # Compute A row base: A + i * nk * 8
    movq    %rcx, %rdx
    imulq   %r14, %rdx      # ddx = i * nk
    leaq    (%r11, %rdx, 8), %rdx  # rdx = A + i*nk*8 (row i of A)

    xorl    %esi, %esi      # j

.p1_j:
    cmpq    %r13, %rsi
    jge     .p1_next_i

    # B col j: we access B[k*nj + j], stride = nj*8
    # Compute B + j*8 for base of column j
    leaq    (%r10, %rsi, 8), %r14  # Wait, r14 is nk. Use another reg.
    # Use rax as scratch
    leaq    (%r10, %rsi, 8), %rax  # rax = B + j*8

    xorpd   %xmm2, %xmm2    # sum = 0

    xorl    %edx, %edx      # k

.p1_k:
    cmpq    %r14, %rdx
    jge     .p1_k_done

    # A[i][k] = [rdx + dx*8]  where rdx = A row base
    movsd   (%rdx,%rdx,8), %xmm3  # No, k is in edx (lower 32 bits), use (%rdx,%rdx,8)? 
    # k is in edx. Address = rdx_base + edx*8
    # But edx is 32-bit. Use:
    # movsd (%rdx,%rdx,8), %xmm3  -- this uses %edx as index, scale 8
    # Yes, AT&T: movsd src, dst where src = (%base, %index, scale)
    # %edx is 32-bit, will be zero-extended. Fine.

    movsd   (%rdx,%rdx,8), %xmm3   # A[i][k]

    # B[k][j] = [rax + k*nj*8]
    # rax = B + j*8, so B[k*nj+j] = rax + k*nj*8
    # Need to compute k*nj*8. We have k in edx.
    # Multiply edx by r13 (nj) to get k*nj, then *8
    # But we can't easily do this with lea in one go with the base.
    # Let's precompute stride and use a pointer that we increment.

    # Alternative: keep a pointer to B[k][j] and increment by nj*8 each k.
    # But we're already in the loop. Let me restructure.

    # Actually, let me just compute the address properly.
    # B[k][j] address = B_ptr + (k * nj + j) * 8
    # = (B_ptr + j*8) + k * (nj * 8)
    # So if I have base_B_j = B_ptr + j*8, then each k adds nj*8.

    # I'll use a separate register for the B pointer that I increment.
    # But I'm using rax for base_B_j. Let me use a dedicated pointer.

    # Let me restructure: before the k loop, set up:
    #   ptr_B = B + j*8
    #   In each k iteration: load [ptr_B], then ptr_B += nj*8
    # But I also need A[i][k] which I can do with ptr_A that increments by 8.

    # Let me redo Phase 1 with pointer increment approach.

    # Actually, let me just write it cleanly. I'll use explicit address computation each time since it's scalar.

    # For now, let me fix the immediate errors: movsd expects memory operands.
    # The issue was using movsd with a register as first operand in some places,
    # or the syntax was wrong.

    # Let me just write a clean scalar implementation.

.p1_k_inner:
    # A[i][k]: base_A_row + k*8
    # We have rdx = A row base (A + i*nk*8)
    # k is in edx
    movq    %rdx, %r15      # No, r15 is nl. Use rax or another.
    # Use: leaq (%rdx, %rdx, 8), %rax  -> no, that's rdx*9
    # leaq (, %rdx, 8), %rax -> rax = rdx*8, but rdx is already the base
    # I want: addr = rdx_base + edx*8
    # leaq (%rdx, %rdx, 8), %rax gives (rdx + rdx*8) = 9*rdx, wrong.
    # I need: leaq (%rdx_base, %rdx, 8), %rax
    # But %rdx_base is in %rdx. So:
    # movq %rdx, %rax
    # leaq (%rax, %rdx, 8), %rax  -> rax = rax + rdx*8 = base + k*8. Yes!

    # But I'm overwriting rdx. Let me save the A row base.
    # This is getting complicated. Let me just compute linear index and multiply.

    # Simple approach:
    # linear_A = i * nk + k
    # addr_A = A + linear_A * 8

    movq    %rcx, %rax       # rax = i
    imulq   %r14, %rax       # rax = i * nk
    addq    %rdx, %rax       # rax = i * nk + k
    leaq    (%r11, %rax, 8), %rax  # rax = A + (i*nk+k)*8
    movsd   (%rax), %xmm3

    # B[k][j]: linear_B = k * nj + j
    # addr_B = B + linear_B * 8
    movq    %rdx, %rax       # rax = k
    imulq   %r13, %rax       # rax = k * nj
    addq    %rsi, %rax       # rax = k * nj + j
    leaq    (%r10, %rax, 8), %rax  # rax = B + (k*nj+j)*8
    movsd   (%rax), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rdx
    cmpq    %r14, %rdx
    jl      .p1_k_inner

.p1_k_done:
    # Store alpha * sum to tmp[i][j]
    # linear_tmp = i * nj + j
    # addr_tmp = tmp + linear_tmp * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    leaq    (%rbx, %rax, 8), %rax
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rax)

    incq    %rsi
    cmpq    %r13, %rsi
    jl      .p1_j

.p1_next_i:
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .p1_i

.p1_done:
    # ============================================
    # Phase 2: D = beta * D + (tmp * C)
    # ============================================
    xorl    %ecx, %ecx      # i

.p2_i:
    cmpq    %r12, %rcx
    jge     .p2_done

    xorl    %esi, %esi      # j (over nl)

.p2_j:
    cmpq    %r15, %rsi
    jge     .p2_next_i

    xorpd   %xmm2, %xmm2    # sum = 0

    xorl    %edx, %edx      # k (over nj)

.p2_k:
    cmpq    %r13, %rdx
    jge     .p2_k_done

    # tmp[i][k]: linear = i * nj + k
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rdx, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   (%rax), %xmm3

    # C[k][j]: linear = k * nl + j
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    leaq    (%r9, %rax, 8), %rax
    movsd   (%rax), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .p2_k

.p2_k_done:
    # D[i][j] = beta * D[i][j] + sum
    # linear_D = i * nl + j
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    leaq    (%r8, %rax, 8), %rax

    movsd   (%rax), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rax)

    incq    %rsi
    cmpq    %r15, %rsi
    jl      .p2_j

.p2_next_i:
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .p2_i

.p2_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
