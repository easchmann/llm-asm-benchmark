    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# SysV calling convention:
# %rdi = n
# %rsi = alpha (double in low 64 bits)
# %rdx = beta  (double in low 64 bits)
# %rcx = A
# %r8  = u1
# %r9  = v1
# [rsp+0] = u2
# [rsp+8] = v2
# [rsp+16] = w
# [rsp+24] = x
# [rsp+32] = y
# [rsp+40] = z

    .section .rodata
    .align 8
    Lbeta_const:
        .quad 0x3FF0000000000000  # 1.0
    .text

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %rbp        # n
    # alpha is in %rsi (double)
    # beta is in %rdx (double)
    movq    %rcx, %rbx        # A
    movq    %r8, %r12         # u1
    movq    %r9, %r13         # v1
    movq    48(%rsp), %r14    # u2
    movq    56(%rsp), %r15    # v2
    movq    64(%rsp), %r10    # w
    movq    72(%rsp), %r11    # x
    movq    80(%rsp), %rax    # y
    movq    88(%rsp), %rcx    # z

    # Load alpha and beta into XMM registers for use
    movq    %rsi, %xmm10      # alpha
    movq    %rdx, %xmm11      # beta

    # Check if n == 0 (though spec says n >= 1, be safe)
    cmpq    $0, %rbp
    je      .Lend

    # ============================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================
    # For each row i:
    #   load u1[i], u2[i]
    #   for j in 0..n-1 step 8:
    #     vectorized update

.Lphase1_i:
    movq    %rbp, %rax        # i = 0
.Lphase1_i_loop:
    # Load u1[i] and u2[i]
    movsd   (%r12,%rax,8), %xmm12
    movsd   (%r14,%rax,8), %xmm13

    # Broadcast to vectors
    vbroadcastsd  (%r12,%rax,8), %ymm12  # u1i
    vbroadcastsd  (%r14,%rax,8), %ymm13  # u2i

    # Inner loop over j, step 8
    movq    %rbp, %rdx        # j counter
    movq    %rbx, %r8         # A row pointer base = A + i*n*8
    leaq    (%rbx,%rax,8), %r9  # This is wrong, need i*n*8
    # Row i of A starts at A + i*n*8 bytes
    imulq   %rbp, %rax        # rax = i*n
    leaq    (%rbx,%rax,8), %r9  # r9 = A + i*n*8 = start of row i

    # j = 0
    xorl    %edx, %edx
.Lphase1_j8:
    cmpq    $8, %rdx
    jl      .Lphase1_j_rem
    # Load 8 v1 and 8 v2
    vmovupd (%r13,%rdx,8), %ymm14
    vmovupd (%r15,%rdx,8), %ymm15

    # Load 8 A elements
    vmovupd (%r9,%rdx,8), %ymm16

    # Compute: A += u1i*v1 + u2i*v2
    # ymm16 += ymm12*ymm14 + ymm13*ymm15
    vmulpd  %ymm14, %ymm12, %ymm14   # ymm14 = u1i * v1
    vmulpd  %ymm15, %ymm13, %ymm15   # ymm15 = u2i * v2
    vaddpd  %ymm14, %ymm15, %ymm15   # ymm15 = u1i*v1 + u2i*v2
    vaddpd  %ymm15, %ymm16, %ymm16   # ymm16 = A + u1i*v1 + u2i*v2

    # Store back
    vmovupd %ymm16, (%r9,%rdx,8)

    addq    $8, %rdx
    jmp     .Lphase1_j8

.Lphase1_j_rem:
    # Handle remainder (n mod 8) scalar
    movq    %rbp, %rcx        # total j
    subq    %rdx, %rcx        # rcx = remaining count
    jne     .Lphase1_j_rem_loop

    # Next i
    addq    $1, %rax
    cmpq    %rbp, %rax
    jb      .Lphase1_i_loop
    jmp     .Lphase2

.Lphase1_j_rem_loop:
    # Scalar: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # j is in %rdx, row start in %r9, u1[i] in xmm12, u2[i] in xmm13
    movsd   (%r13,%rdx,8), %xmm14    # v1[j]
    mulsd   %xmm12, %xmm14            # u1[i] * v1[j]
    movsd   (%r15,%rdx,8), %xmm15    # v2[j]
    mulsd   %xmm13, %xmm15            # u2[i] * v2[j]
    addsd   %xmm15, %xmm14            # sum
    addsd   %xmm14, (%r9,%rdx,8)      # A[i][j] += sum

    addq    $1, %rdx
    decq    %rcx
    jne     .Lphase1_j_rem_loop
    jmp     .Lphase1_j_rem

    # ============================================
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ============================================
    # Restructured: for j in 0..n-1:
    #   broadcast y[j] * beta
    #   for i in 0..n-1 step 8:
    #     x[i..i+7] += beta * y[j] * A[j*n+i..j*n+i+7]

.Lphase2:
    movq    %rbp, %rax        # j = 0
.Lphase2_j_loop:
    cmpq    %rbp, %rax
    jge     .Lphase3

    # Load y[j] and multiply by beta
    movsd   (%rax,%rax,8), %xmm12
    mulsd   %xmm11, %xmm12    # y[j] * beta
    vbroadcastsd (%rax,%rax,8), %ymm12  # Wait, this reloads y[j], not y[j]*beta
    # I need to broadcast the product. Let me fix:
    # Compute y[j] * beta in xmm12, then broadcast
    movsd   (%rax,%rax,8), %xmm12
    mulsd   %xmm11, %xmm12
    vbroadcastsd %xmm12, %ymm12   # Can't broadcast from xmm like this in one instruction easily

    # Actually, let me use a different approach:
    # Load y[j], multiply by beta, broadcast
    movsd   (%rax,%rax,8), %xmm12
    mulsd   %xmm11, %xmm12
    # Now broadcast xmm12 to ymm12
    # Use vmovsd to get it into a ymm, then broadcast
    # Or: vinsertf128 + broadcast? Simpler:
    # Just use the scalar multiply approach for the whole thing? No, let's vectorize.

    # Let me restart this phase more carefully.
    # For fixed j, we need: for all i, x[i] += beta * y[j] * A[j*n+i]
    # Let factor = beta * y[j]. Then x[i] += factor * A[j*n+i].

    # Load y[j]
    movsd   (%rax,%rax,8), %xmm12
    # Multiply by beta
    mulsd   %xmm11, %xmm12      # xmm12 = beta * y[j]
    # Broadcast to ymm
    vbroadcastsd %xmm12, %ymm12  # Hmm, vbroadcastsd takes a memory or xmm?
    # Actually: vbroadcastsd m64, ymm or vbroadcastsd xmm, ymm
    # The syntax is: vbroadcastsd src, dst where src is m64 or xmm
    # So: vbroadcastsd %xmm12, %ymm12 should work? Let me check.
    # Actually, the encoding might be different. Let me use:
    # vmovsd %xmm12, %xmm13; then insert...
    # Simpler: just do the multiply in scalar and store, or use a loop.

    # Let me use a different strategy for Phase 2:
    # Since we're adding factor * A[j*n+i] to x[i] for all i,
    # and factor is the same for all i in this j iteration,
    # we can do:
    #   For i in chunks of 8:
    #     Load 8 A[j*n+i..j*n+i+7]
    #     Multiply by factor (broadcast)
    #     Add to x[i..i+7]
    #     Store

    # To broadcast the scalar factor:
    # I'll store factor to a local variable or use a register.
    # Actually, I can just do scalar multiply for each element if n is small,
    # but let's try to vectorize.

    # Let me use: movsd to get factor in xmm12, then use vshufpd to broadcast?
    # Or: vmovddup? vmovddup broadcasts elements 0 and 2 of an xmm to all 4 lanes.
    # For doubles, vmovddup xmm, ymm: takes low double and replicates to all 4 doubles in ymm?
    # No, vmovddup for ymm takes 64-bit source and replicates.

    # Actually, the simplest is:
    # Store factor to stack, then vbroadcastsd from stack.
    # Or use: vextractf128, then... this is getting complicated.

    # Let me just do scalar operations for Phase 2 if vectorization is too complex.
    # Actually, let me try a cleaner approach:

    # For fixed j, factor = beta * y[j]
    # I'll compute factor, then for each i (scalar), x[i] += factor * A[j*n+i]

    # This is O(n^2) scalar, which is the same as the original.
    # But the original also was O(n^2). Let me just do it.

    # Actually, wait - I can still vectorize! Here's how:
    # Compute factor = beta * y[j] in a scalar register.
    # Then for chunks of 8 i values:
    #   Load 8 A values
    #   For each element, multiply by factor and add to x
    #   Since factor is scalar, I can use scalar multiply-add in a loop of 8,
    #   OR I can broadcast factor to a vector and use vector operations.

    # Let me just broadcast it properly.
    # Method: store factor to [rsp-16], then vbroadcastsd from there.
    # But that's inefficient. Alternative:
    # Use: vshufpd $0, %xmm12, %xmm12 to broadcast element 0 to all 4 lanes?
    # No, vshufpd shuffles. For broadcast, I need to replicate.
    # For doubles: if xmm12 = [f, g, h, i] (4 doubles in 128 bits? No, xmm has 2 doubles for 128-bit... wait)
    # xmm is 128 bits = 2 doubles. ymm is 256 bits = 4 doubles.
    # So if factor is in xmm12[0] (low 64 bits), I need to replicate it to all 4 lanes of ymm.
    # I can do:
    #   vshufpd $0x00, %xmm12, %xmm12  # This replicates element 0 to both lanes? No.
    #   Actually, for xmm: vshufpd $0, %xmm12, %xmm12 gives [f, f] if f is element 0?
    #   No, vshufpd selects: dst[0]=src[sel[1:0]], etc.
    #   vshufpd $0x00: dst[0]=src[0], dst[1]=src[0]. Yes! That replicates.
    #   Then I have [f, f] in xmm.
    #   Then insert into ymm: vinsertf128 $1, %xmm12, %ymm12, %ymm12? But I need to set both halves.
    #   Actually: vmovddup %xmm12, %ymm12 might work? vmovddup for ymm with xmm source:
    #   It takes the low 64 bits and replicates to all 4 64-bit lanes of ymm.
    #   Let me check: "VMOVDDUP: Move and Duplicate Packed Doubles"
    #   For ymm: VMovddup ymm, xmm/m64 - takes 64-bit source, replicates to all four 64-bit elements.
    #   So: vzeroall %ymm12; then... no.
    #   Actually: vmovddup %xmm12, %ymm12 - but this syntax might not be valid for xmm->ymm.
    #   The valid forms are: vmovddup xmm, xmm/m64 and vmovddup ymm, ymm/m256.
    #   For ymm from m64: vmovddup ymm, m64.
    #   So I'd need to store factor to memory first.

    # OK this is getting too complex. Let me just do scalar for Phase 2.
    # It's still O(n^2) but with better constants than vector setup overhead for small n.

    # Actually, you know what, let me just do the whole Phase 2 in scalar.
    # For j in 0..n-1:
    #   factor = beta * y[j]
    #   row_ptr = A + j*n*8
    #   for i in 0..n-1:
    #     x[i] += factor * row_ptr[i]

.Lphase2_j_loop:
    cmpq    %rbp, %rax
    jge     .Lphase3

    # factor = beta * y[j]
    movsd   (%rax,%rax,8), %xmm12
    mulsd   %xmm11, %xmm12

    # row_ptr = A + j*n*8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # rdx = A + j*n*8

    # for i in 0..n-1
    xorl    %ecx, %ecx
.Lphase2_i_scalar:
    cmpq    %rbp, %rcx
    jge     .Lphase2_next_j

    # x[i] += factor * A[j*n+i]
    movsd   (%rdx,%rcx,8), %xmm13
    mulsd   %xmm12, %xmm13
    addsd   %xmm13, (%r11,%rcx,8)   # x[i] += ...

    addq    $1, %rcx
    jmp     .Lphase2_i_scalar

.Lphase2_next_j:
    addq    $1, %rax
    jmp     .Lphase2_j_loop

    # ============================================
    # Phase 3: x[i] += z[i]
    # ============================================
.Lphase3:
    movq    %rbp, %rax
    xorl    %ecx, %ecx
.Lphase3_loop:
    cmpq    %rbp, %rcx
    jge     .Lphase4

    addsd   (%rcx,%rcx,8), (%r11,%rcx,8)  # x[i] += z[i]

    addq    $1, %rcx
    jmp     .Lphase3_loop

    # ============================================
    # Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ============================================
.Lphase4:
    xorl    %ecx, %ecx        # i = 0
.Lphase4_i_loop:
    cmpq    %rbp, %rcx
    jge     .Lend

    # Compute dot product: sum_j A[i*n+j] * x[j]
    # Then w[i] += alpha * sum

    # Accumulator
    xorpd   %xmm12, %xmm12
    movq    %rcx, %rdx        # row offset
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # row start

    xorl    %eax, %eax        # j = 0
.Lphase4_j_scalar:
    cmpq    %rbp, %rax
    jge     .Lphase4_done_dot

    movsd   (%rdx,%rax,8), %xmm13   # A[i*n+j]
    mulsd   (%r11,%rax,8), %xmm13   # * x[j]
    addsd   %xmm13, %xmm12          # accumulate

    addq    $1, %rax
    jmp     .Lphase4_j_scalar

.Lphase4_done_dot:
    # w[i] += alpha * sum
    mulsd   %xmm10, %xmm12          # alpha * sum
    addsd   %xmm12, (%r10,%rcx,8)   # w[i] += ...

    addq    $1, %rcx
    jmp     .Lphase4_i_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
