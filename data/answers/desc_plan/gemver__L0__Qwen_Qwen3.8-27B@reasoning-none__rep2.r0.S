    .section .text
    .globl gemver
    .type gemver, @function

    # gemver(long n, double alpha, double beta, double *A, const double *u1,
    #        const double *v1, const double *u2, const double *v2,
    #        double *w, double *x, const double *y, const double *z)
    #
    # System V AMD64 ABI:
    # rdi = n
    # rsi = alpha
    # rdx = beta
    # rcx = A
    # r8  = u1
    # r9  = v1
    # [rsp+8]  = u2
    # [rsp+16] = v2
    # [rsp+24] = w
    # [rsp+32] = x
    # [rsp+40] = y
    # [rsp+48] = z

    # We'll use:
    # rbx = n (loop bounds, kept in register)
    # rbp = n*8 (row stride in bytes)
    # r12 = A base
    # r13 = u1 base
    # r14 = v1 base
    # r15 = u2 base
    # r10 = v2 base
    # r11 = w base
    # r16? no, r15 is last callee-saved. Let's use r10-r15 and rbx, rbp
    # Actually callee-saved: rbx, rbp, r12, r13, r14, r15
    # Caller-saved we can use freely: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11

    # Plan:
    # - Save callee-saved regs
    # - Phase 1: Update A with outer products
    # - Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]  (reordered: for j, for i)
    # - Phase 3: x[i] += z[i]
    # - Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # - Restore and return

    # We'll use YMM registers for AVX2 (256-bit, 4 doubles)
    # For scalar remainder, use XMM or scalar SSE

    # Let's define the phases carefully.

    # Phase 1: for i in 0..n-1, for j in 0..n-1, A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    #   Vectorize over j (contiguous in A and in v1, v2)
    #   For each i:
    #     broadcast u1[i] to YMM0, u2[i] to YMM1
    #     loop j over n, step 4:
    #       load v1[j..j+3], v2[j..j+3]
    #       load A[i*n+j..j+3]
    #       A_row += YMM0*v1_vec + YMM1*v2_vec
    #     handle remainder (n%4) scalar

    # Phase 2: for j in 0..n-1, for i in 0..n-1, x[i] += beta * A[j*n+i] * y[j]
    #   For each j:
    #     scalar = beta * y[j]  (broadcast to YMM)
    #     loop i over n, step 4:
    #       load A[j*n+i..i+3], x[i..i+3]
    #       x_vec += scalar * A_vec
    #     handle remainder scalar

    # Phase 3: x[i] += z[i], element-wise, vectorize

    # Phase 4: for i in 0..n-1, w[i] += alpha * sum_j A[i*n+j]*x[j]
    #   For each i:
    #     accumulate dot product of A[i*n..i*n+n-1] with x[0..n-1]
    #     Vectorize over j, accumulate in YMM, then reduce to scalar
    #     w[i] += alpha * acc

    # Let's write it out.

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx        # rbx = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = u1
    movq    %r9,  %r14        # r14 = v1
    movq    8(%rsp),  %r15    # r15 = u2 (after 6 pushes, offset shifted by 48)
    # Wait: after 6 pushes, rsp is at original_rsp - 48
    # Original stack layout:
    #   [rsp]     = return addr
    #   [rsp+8]   = u2
    #   [rsp+16]  = v2
    #   [rsp+24]  = w
    #   [rsp+32]  = x
    #   [rsp+40]  = y
    #   [rsp+48]  = z
    # After 6 pushes (48 bytes), new rsp = old_rsp - 48
    # So old [rsp+8] = new [rsp+56]
    # Let me recalculate:
    # We pushed 6 regs, so 6*8 = 48 bytes
    # New rsp = old_rsp - 48
    # old_rsp + 8  = new_rsp + 56  -> u2
    # old_rsp + 16 = new_rsp + 64  -> v2
    # old_rsp + 24 = new_rsp + 72  -> w
    # old_rsp + 32 = new_rsp + 80  -> x
    # old_rsp + 40 = new_rsp + 88  -> y
    # old_rsp + 48 = new_rsp + 96  -> z

    movq    56(%rsp), %r15    # r15 = u2
    movq    64(%rsp), %r10    # r10 = v2
    movq    72(%rsp), %r11    # r11 = w
    movq    80(%rsp), %r8     # r8  = x
    movq    88(%rsp), %r9     # r9  = y
    movq    96(%rsp), %r16?   # Can't use r16. Let's use different regs

    # Let me redo register allocation more carefully.
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # I'll use:
    #   rbx = n
    #   rbp = n*8 (row stride)
    #   r12 = A
    #   r13 = u1
    #   r14 = v1
    #   r15 = u2
    #   r10 = v2
    #   r11 = w
    #   r8  = x
    #   r9  = y
    #   rax = i loop counter
    #   rcx = j loop counter / temp
    #   rdx = temp
    #   rsi = alpha (but we need it later, save in xmm)
    #   For scalars: we'll keep alpha and beta in xmm regs

    # Let me restart the prologue cleanly.

    # Actually, let me just redo this properly.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Fresh start
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx        # n
    # rbp = n * 8
    leaq    (%rdi, %rdi*7), %rbp   # rbp = 8*n
    # Or: imulq %rdi, %rbp, 8 -- but lea is fine for small multipliers
    # Actually 8*n: leaq 0(%rdi), %rax; shlq $3, %rax; movq %rax, %rbp
    # But lea (rdi, rdi*7) = 8*rdi, yes.

    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # u1
    movq    %r9,  %r14        # v1
    # After 6 pushes, stack offsets:
    # u2 at [rsp+56], v2 at [rsp+64], w at [rsp+72], x at [rsp+80], y at [rsp+88], z at [rsp+96]
    movq    56(%rsp), %r15    # u2
    movq    64(%rsp), %r10    # v2
    movq    72(%rsp), %r11    # w
    movq    80(%rsp), %r8     # x
    movq    88(%rsp), %r9     # y
    movq    96(%rsp), %rdi    # z (temp, we'll save it)

    # Save z to a callee-saved? No, we only have 6. Let's use rdi temporarily
    # and re-save if needed. Or we can just reload from stack each time.
    # For simplicity, let's keep z pointer on stack and load when needed.

    # alpha in rsi, beta in rdx -- save to xmm
    movsd   %rsi, (%rsp)      # save alpha on stack (we'll use it in phase 4)
    movsd   %rdx, 8(%rsp)     # save beta on stack (use in phase 2)

    # Check if n == 0 (shouldn't happen per spec, but be safe)
    testq   %rbx, %rbx
    je      .Ldone

    # ===================== Phase 1 =====================
    # for i = 0 to n-1:
    #   broadcast u1[i] to YMM0, u2[i] to YMM1
    #   for j = 0 to n-1 step 4:
    #     load v1[j..j+3], v2[j..j+3], A[i*n+j..j+3]
    #     A_row += YMM0*v1 + YMM1*v2
    #   handle remainder j (n%4)

    # We'll loop i from 0 to n-1
    xorq    %rax, %rax        # i = 0
.Lp1_i_loop:
    cmpq    %rbx, %rax
    jge     .Lp1_done

    # Load u1[i] and u2[i], broadcast
    movsd   (%r13, %rax, 8), %xmm0   # u1[i]
    vbroadcastsd %xmm0, %ymm0
    movsd   (%r15, %rax, 8), %xmm1   # u2[i]
    vbroadcastsd %xmm1, %ymm1

    # Pointer to A[i*n]
    leaq    (%r12, %rax, 8, 8), %rcx  # rcx = A + i*n*8 = A[i*n]

    # Loop over j, vector of 4
    xorq    %rdx, %rdx        # j = 0
    movq    %rbx, %r10        # save n for inner loop bound
.Lp1_j_vec:
    cmpq    %r10, %rdx
    jge     .Lp1_j_scalar

    # Load 4 doubles from v1[j..j+3]
    vmovupd 0(%r14, %rdx, 8), %ymm2
    # Load 4 doubles from v2[j..j+3]
    vmovupd 0(%r10, %rdx, 8), %ymm3
    # Load 4 doubles from A row
    vmovupd 0(%rcx, %rdx, 8), %ymm4

    # Compute YMM0 * ymm2 + YMM1 * ymm3
    vmulpd  %ymm0, %ymm2, %ymm2     # ymm2 = u1[i] * v1_vec
    vmulpd  %ymm1, %ymm3, %ymm3     # ymm3 = u2[i] * v2_vec
    vaddpd  %ymm3, %ymm2, %ymm2     # ymm2 = sum
    vaddpd  %ymm2, %ymm4, %ymm4     # ymm4 = A_row + sum

    # Store back
    vmovupd %ymm4, 0(%rcx, %rdx, 8)

    addq    $4, %rdx
    jmp     .Lp1_j_vec

.Lp1_j_scalar:
    # Handle remainder: j = r10 - (r10 % 4) to n-1
    # Compute remainder count
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp1_next_i

    # Loop over scalar elements
    xorq    %rdi, %rdi
.Lp1_j_scalar_loop:
    cmpq    %rcx, %rdi
    jge     .Lp1_next_i

    # j = (rbx - rcx) + rdi
    leaq    (%rbx, %rdi), %rdi
    subq    %rcx, %rdi

    # Load A[i*n+j], u1[i]*v1[j], u2[i]*v2[j]
    vmovupd 0(%rcx, %rdi, 8), %xmm4
    vmulpd  %ymm0, 0(%r14, %rdi, 8), %xmm5    # u1[i] * v1[j] (use scalar? no, ymm0 has broadcast)
    # Actually, use scalar multiply
    movsd   0(%r14, %rdi, 8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    movsd   0(%r15, %rdi, 8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovupd %xmm4, 0(%rcx, %rdi, 8)

    addq    $1, %rdi
    jmp     .Lp1_j_scalar_loop

.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i_loop

.Lp1_done:

    # ===================== Phase 2 =====================
    # for j = 0 to n-1:
    #   scalar = beta * y[j]  (broadcast to YMM)
    #   for i = 0 to n-1 step 4:
    #     load A[j*n+i..i+3], x[i..i+3]
    #     x_vec += scalar * A_vec
    #   handle remainder i (n%4)

    # Load beta
    movsd   8(%rsp), %xmm0       # beta
    vbroadcastsd %xmm0, %ymm0    # ymm0 = beta broadcast

    xorq    %rax, %rax           # j = 0
.Lp2_j_loop:
    cmpq    %rbx, %rax
    jge     .Lp2_done

    # y_j = y[j]
    movsd   0(%r9, %rax, 8), %xmm1   # y[j]
    vmulsd  %xmm0, %xmm1, %xmm1      # beta * y[j]
    vbroadcastsd %xmm1, %ymm1        # ymm1 = beta * y[j] broadcast

    # Pointer to A[j*n]
    leaq    (%r12, %rax, 8, 8), %rcx  # rcx = A + j*n*8

    # Loop over i, vector of 4
    xorq    %rdx, %rdx          # i = 0
    movq    %rbx, %r10          # n for inner bound
.Lp2_i_vec:
    cmpq    %r10, %rdx
    jge     .Lp2_i_scalar

    # Load A[j*n+i..i+3]
    vmovupd 0(%rcx, %rdx, 8), %ymm2
    # Load x[i..i+3]
    vmovupd 0(%r8, %rdx, 8), %ymm3

    # x_vec += ymm1 * A_vec
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 0(%r8, %rdx, 8)

    addq    $4, %rdx
    jmp     .Lp2_i_vec

.Lp2_i_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp2_next_j

    xorq    %rdi, %rdi
.Lp2_i_scalar_loop:
    cmpq    %rcx, %rdi
    jge     .Lp2_next_j

    leaq    (%rbx, %rdi), %rdi
    subq    %rcx, %rdi

    # x[i] += beta * y[j] * A[j*n+i]
    movsd   0(%rcx, %rdi, 8), %xmm2    # A[j*n+i]
    vmulsd  %xmm1, %xmm2, %xmm2        # (beta*y[j]) * A
    movsd   0(%r8, %rdi, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovupd %xmm3, 0(%r8, %rdi, 8)

    addq    $1, %rdi
    jmp     .Lp2_i_scalar_loop

.Lp2_next_j:
    addq    $1, %rax
    jmp     .Lp2_j_loop

.Lp2_done:

    # ===================== Phase 3 =====================
    # x[i] += z[i], element-wise
    # z pointer is at 96(%rsp)
    movq    96(%rsp), %r10     # z base

    xorq    %rax, %rax         # i = 0
.Lp3_vec:
    cmpq    %rbx, %rax
    jge     .Lp3_scalar

    vmovupd 0(%r8, %rax, 8), %ymm0
    vmovupd 0(%r10, %rax, 8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r8, %rax, 8)

    addq    $4, %rax
    jmp     .Lp3_vec

.Lp3_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp3_done

    xorq    %rdi, %rdi
.Lp3_scalar_loop:
    cmpq    %rcx, %rdi
    jge     .Lp3_done

    leaq    (%rbx, %rdi), %rdi
    subq    %rcx, %rdi

    movsd   0(%r8, %rdi, 8), %xmm0
    movsd   0(%r10, %rdi, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, 0(%r8, %rdi, 8)

    addq    $1, %rdi
    jmp     .Lp3_scalar_loop

.Lp3_done:

    # ===================== Phase 4 =====================
    # for i = 0 to n-1:
    #   acc = sum_j A[i*n+j] * x[j]
    #   w[i] += alpha * acc

    # Load alpha
    movsd   (%rsp), %xmm0       # alpha
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast

    xorq    %rax, %rax          # i = 0
.Lp4_i_loop:
    cmpq    %rbx, %rax
    jge     .Lp4_done

    # Pointer to A[i*n]
    leaq    (%r12, %rax, 8, 8), %rcx

    # Initialize accumulator
    vzeroall %ymm1              # acc = 0

    # Loop over j, vector of 4
    xorq    %rdx, %rdx          # j = 0
    movq    %rbx, %r10
.Lp4_j_vec:
    cmpq    %r10, %rdx
    jge     .Lp4_j_scalar

    vmovupd 0(%rcx, %rdx, 8), %ymm2   # A[i*n+j..j+3]
    vmovupd 0(%r8, %rdx, 8), %ymm3    # x[j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm2       # A * x
    vaddpd  %ymm2, %ymm1, %ymm1       # acc += A*x

    addq    $4, %rdx
    jmp     .Lp4_j_vec

.Lp4_j_scalar:
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .Lp4_reduce

    xorq    %rdi, %rdi
.Lp4_j_scalar_loop:
    cmpq    %rcx, %rdi
    jge     .Lp4_reduce

    leaq    (%rbx, %rdi), %rdi
    subq    %rcx, %rdi

    movsd   0(%rcx, %rdi, 8), %xmm2
    movsd   0(%r8, %rdi, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2
    # Add to scalar part of ymm1
    vextractf64 $0, %ymm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vinsertf64 $0, %xmm1, %ymm1, %ymm1

    addq    $1, %rdi
    jmp     .Lp4_j_scalar_loop

.Lp4_reduce:
    # Reduce ymm1 to scalar
    # ymm1 has 4 doubles: [d0, d1, d2, d3]
    # sum = (d0 + d2) + (d1 + d3) or use horizontal add
    # vextractf128 high, haddpd twice
    vextractf128 $1, %ymm1, %xmm2
    vhaddpd   %xmm2, %xmm1, %xmm1    # [d0+d2, d1+d3] (approximately, haddpd does [0]=a0+a2, [1]=a1+a3 for each 128-bit lane)
    # Actually haddpd: for each 128-bit lane, [0] = elem0+elem2, [1] = elem1+elem3
    # After first haddpd with high and low:
    #   low xmm1: [d0+d2, d1+d3]
    #   But we did vhaddpd xmm2, xmm1, xmm1 which operates on both lanes
    #   Result: [d0+d2, d1+d3, d0+d2, d1+d3] in ymm? No, vhaddpd for XMM:
    #   dst[0] = src1[0] + src2[0]  ... no.
    #   Let me check: VHADDPD is for packed doubles, horizontal pairwise.
    #   For 128-bit: dst[0] = src1[0] + src1[2]? No.
    #   Actually: VADDPD is element-wise. VHADD is not standard. Let me use a different approach.

    # Simpler: extract all 4 and add
    vextractf64 $0, %ymm1, %xmm1
    vextractf64 $1, %ymm1, %xmm2
    vextractf64 $2, %ymm1, %xmm3
    vextractf64 $3, %ymm1, %xmm4
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    # Now xmm1 has scalar sum. Multiply by alpha and add to w[i]
    vmulsd  %xmm0, %xmm1, %xmm1   # alpha * acc
    movsd   0(%r11, %rax, 8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, 0(%r11, %rax, 8)

    addq    $1, %rax
    jmp     .Lp4_i_loop

.Lp4_done:

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver

Wait, I have issues with the scalar remainder handling using ymm1 and vextractf64/vinsertf64. Let me reconsider phase 4's scalar accumulation. When we have a scalar remainder, we're accumulating into ymm1 which already has 4 vector-accumulated values. But actually, the scalar remainder elements should be added to the corresponding positions, but since we're doing a full dot product, all 4 lanes of ymm1 accumulate partial sums from different j ranges. The scalar remainder just adds more to lane 0 (or we could add to any lane since we'll reduce at the end). Actually, since we reduce at the end by summing all 4 lanes, we can add scalar contributions to any lane. Let me add to lane 0.

Also, I need to double-check the `vextractf64` and `vinsertf64` usage. Let me use a simpler approach: keep a separate scalar accumulator for the scalar part.

Let me also fix phase 1 scalar: I used vmulpd with ymm0 and memory, which might not work as intended. Let me use scalar multiplies.

Let me rewrite the whole thing more carefully.


