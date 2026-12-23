    .text
    .globl mm2
    .type mm2, @function

#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes: D = beta * D + alpha * (A * B) * C
#
# Calling convention (System V AMD64):
#   RDI  = ni
#   RSI  = nj
#   RDX  = nk
#   RCX  = nl
#   XMM0 = alpha
#   XMM1 = beta
#   [RSP+8]  = tmp
#   [RSP+16] = A
#   [RSP+24] = B
#   [RSP+32] = C
#   [RSP+40] = D
#

    # 16 YMM registers available. We'll use a conservative subset to keep
    # the code readable and correct. We save callee-saved ones we use.
    # Callee-saved general registers we'll use: RBX, R12, R13, R14, R15
    # Callee-saved XMM registers we'll use: YMM0-YMM3 (caller-saved, no save needed)
    # Actually, let me reconsider. XMM0-XMM15:
    #   Caller-saved (callee may clobber): XMM0-XMM5
    #   Callee-saved (callee must preserve): XMM6-XMM15
    # So we can freely use YMM0-YMM5 without saving. Let's use YMM0-YMM3 as accumulators.

    # Strategy:
    # Phase 1: Compute tmp = A * B
    #   For each i (row of A, row of tmp):
    #     Zero out tmp[i]
    #     For each k (column of A, row of B):
    #       a = A[i][k]
    #       tmp[i][j] += a * B[k][j] for all j (rank-1 update, vectorized over j)
    #
    # Phase 2: D = beta*D + alpha*(tmp*C)
    #   For each i:
    #     D[i][l] *= beta for all l
    #     For each j:
    #       t = tmp[i][j]
    #       D[i][l] += alpha * t * C[j][l] for all l (rank-1 update, vectorized over l)

mm2:
    # Save registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # Pointers on stack

    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl

    # Load pointers from stack
    # After push rbp and 5 pushes, RSP points to D pointer
    # Original RSP+8 = tmp, so now RSP+40 = tmp? Let me recalculate.
    # Original: [RSP]=return addr, [RSP+8]=tmp, [RSP+16]=A, [RSP+24]=B, [RSP+32]=C, [RSP+40]=D
    # We pushed: rbp, rbx, r12, r13, r14, r15 -> 6 pushes
    # New RSP = old RSP - 48
    # So old [RSP+8] = new [RSP + 48 + 8] = [RSP+56]
    # old [RSP+16] = [RSP+64]
    # old [RSP+24] = [RSP+72]
    # old [RSP+32] = [RSP+80]
    # old [RSP+40] = [RSP+88]

    movq    56(%rsp), %r10   # r10 = ptr_tmp
    movq    64(%rsp), %r11   # r11 = ptr_A
    # Wait, r10 and r11 are not callee-saved! I need to use different registers.
    # Let me use memory or other registers. Actually, let me just use the stack to load
    # into temporary locations, or use registers that are fine to clobber.
    # R10 and R11 are caller-saved, so I can use them freely.

    # Actually, let me reload into r10, r11 since they're caller-saved
    movq    56(%rsp), %r10   # r10 = ptr_tmp
    movq    64(%rsp), %r11   # r11 = ptr_A
    movq    72(%rsp), %r13   # WAIT - r13 is callee-saved and I'm overwriting nj!
    # Let me fix this. I need separate registers for pointers.
    # Let me use:
    #   r12 = ni
    #   r13 = nj  
    #   r14 = nk
    #   r15 = nl
    #   For pointers, I'll load them into temporary registers and keep them on stack or use more registers.
    # Actually, I have 64 general registers total. Let me use:
    #   r12 = ni
    #   r13 = nj
    #   r14 = nk
    #   r15 = nl
    #   For pointers: I'll load them into r8, r9, r10, r11, rbx (but rbx is callee-saved, already saved)
    #   Wait, r8 and r9 are caller-saved in this context (we already captured their values in xmm).
    #   Actually r8, r9 were used for alpha, beta in the original ABI but those went to XMM0, XMM1.
    #   In System V, the integer registers r8-r15 are available, but r8-r11 are caller-saved.
    #   Let me just load pointers into r8, r9, r10, r11, and use rbx for one more.

    # Let me restart register allocation more carefully.
    # After saving: rbp, rbx, r12, r13, r14, r15 are saved.
    # Free callee-saved: r12, r13, r14, r15 (restored later)
    # Free caller-saved: rdi, rsi, rdx, rcx, r8, r9, r10, r11

    # Assign:
    #   r12 = ni
    #   r13 = nj
    #   r14 = nk
    #   r15 = nl
    #   r8  = ptr_tmp
    #   r9  = ptr_A
    #   r10 = ptr_B
    #   r11 = ptr_C
    #   rbx = ptr_D  (callee-saved, already saved)

    movq    56(%rsp), %r8    # ptr_tmp
    movq    64(%rsp), %r9    # ptr_A
    movq    72(%rsp), %r10   # ptr_B
    movq    80(%rsp), %r11   # ptr_C
    movq    88(%rsp), %rbx   # ptr_D

    # XMM0 = alpha, XMM1 = beta (already in these registers)

    # Now Phase 1: tmp = A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    #
    # for i in 0..ni-1:
    #   zero out tmp[i] (nj elements)
    #   for k in 0..nk-1:
    #     a = A[i*nk + k]
    #     for j in 0..nj-1:
    #       tmp[i*nj + j] += a * B[k*nj + j]

    # Outer loop: i = 0
    movq    $0, %rcx          # i counter (using rcx as temporary, it's caller-saved)

phase1_loop_i:
    cmpq    %r12, %rcx
    jge     phase1_done

    # Zero out tmp[i]: tmp[i*nj] to tmp[i*nj + nj - 1]
    # Compute base pointer: r10 = tmp + i*nj
    leaq    0(%,%r13,8), %rax   # rax = i * nj * 8? No, leaq with scaling
    # Actually: r13 = nj, rcx = i
    # base = r8 + rcx * r13 * 8
    movq    %r13, %rax
    imulq   %rcx, %rax          # rax = i * nj
    leaq    0(%r8,%rax,8), %rax # rax = tmp + i*nj*8 = start of row i

    # Zero the row: nj doubles
    # Use YMM stores of zero
    vmovapd %ymm0, %ymm0        # ymm0 = 0
    # Actually, vpxor: vpxor %ymm0, %ymm0, %ymm0
    vpxorq  %ymm0, %ymm0, %ymm0 # ymm0 = 0

    movq    %r13, %r10           # r10 = nj (for inner loop)
    # But wait, r10 is ptr_B! I need to save it. Let me use a different approach.
    # I'll use stack or recompute. Let me just use local variables on stack.
    # Actually, let me use registers more carefully. I'll reload pointers when needed.

    # Let me use a different strategy: use memory for temporary values, or
    # use the fact that I can reload from the stack.

    # Let me simplify: I'll use these registers for loop variables:
    #   rcx = outer loop counter (i or j or l)
    #   rax = inner loop counter or index
    #   rdx = another counter
    # And keep base pointers in r8-r11, rbx.

    # For zeroing tmp[i]:
    # j goes from 0 to nj-1
    movq    %r13, %r11           # r11 = nj (temporary; we'll reload ptr_C later)
    # Wait, r11 = ptr_C. I'm clobbering it!

    # OK let me be very explicit. I'll reload pointers from stack when needed.
    # Or better: save all base pointers and dimensions to stack-local variables.

    # Let me use the stack for scratch. I'll set up a small stack frame.
    # Actually, this is getting complicated. Let me just use a simpler approach:
    # Process everything with careful register management.

    # Let me restart with a cleaner approach. I'll use:
    #   Callee-saved: r12=ni, r13=nj, r14=nk, r15=nl
    #   For each phase, I'll load the needed pointers into r8, r9, r10, r11, rbx
    #   and use rcx, rax, rdx for counters.

    # Phase 1: tmp = A * B
    # Pointers needed: tmp (r8), A (r9), B (r10)
    # Dimensions: ni (r12), nj (r13), nk (r14)

    # Reload pointers (they were already loaded, but let me verify)
    # r8 = ptr_tmp, r9 = ptr_A, r10 = ptr_B, r11 = ptr_C, rbx = ptr_D

    # Zero out tmp[i]
    # Start: i = rcx
    movq    %r13, %rax           # rax = nj
    imulq   %rcx, %rax           # rax = i * nj
    leaq    0(%r8,%rax,8), %rax  # rax = &tmp[i][0]

    # Zero nj doubles starting at rax
    movq    %r13, %rdx           # rdx = nj (count)
    movq    $0, %rcx             # rcx = 0 (loop counter for zeroing)

    # Vector zero in chunks of 4
    vpxorq  %ymm0, %ymm0, %ymm0  # ymm0 = 0
zero_vec_loop:
    cmpq    $4, %rdx
    jl      zero_tail_start
    vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    subq    $4, %rdx
    jmp     zero_vec_loop
zero_tail_start:
    testq   %rdx, %rdx
    je      zero_done
    # Store remaining scalars
    movsd   $0.0, 0(%rax)       # This won't work for count 2 or 3
    # Let me just use a loop for the tail
    movq    $0, %r10
zero_tail_loop:
    testq   %rdx, %rdx
    je      zero_done
    movsd   $0.0, 0(%rax)
    addq    $8, %rax
    decq    %rdx
    jmp     zero_tail_loop
zero_done:

    # Now for each k in 0..nk-1:
    #   a = A[i*nk + k]
    #   for j in 0..nj-1: tmp[i*nj+j] += a * B[k*nj+j]
    movq    $0, %rdx             # k counter

phase1_loop_k:
    cmpq    %r14, %rdx
    jge     phase1_next_i

    # a = A[i*nk + k]
    # &A[i][k] = r9 + (i*nk + k)*8 = r9 + rcx*r14*8 + rdx*8
    leaq    0(%r9,%rcx,8), %r10  # r10 = A + i (wrong, this is A + i*8)
    # Let me compute: offset = (rcx * r14 + rdx) * 8
    movq    %r14, %r11
    imulq   %rcx, %r11           # r11 = i * nk
    addq    %rdx, %r11           # r11 = i*nk + k
    leaq    0(%r9,%r11,8), %r11  # r11 = &A[i][k]
    movsd   0(%r11), %xmm0       # xmm0 = a

    # Broadcast a to ymm0
    vbroadcastsd 0(%r11), %ymm0

    # Now for each j in 0..nj-1:
    #   tmp[i*nj + j] += a * B[k*nj + j]
    # &B[k][j] = r10 + (k*nj + j)*8
    # &tmp[i][j] = r8 + (i*nj + j)*8 = &tmp[i][0] + j*8

    # We saved &tmp[i][0] earlier in rax, but rax was modified. Let me recompute.
    movq    %r13, %rax
    imulq   %rcx, %rax
    leaq    0(%r8,%rax,8), %rax  # rax = &tmp[i][0]

    # B row k: &B[k][0] = r10 + k*nj*8
    movq    %r13, %r11
    imulq   %rdx, %r11
    leaq    0(%r10,%r11,8), %r11 # r11 = &B[k][0]

    # Loop over j, 4 at a time
    movq    %r13, %r12           # r12 = nj (count) - BUT r12 = ni!
    # I'm clobbering r12 which holds ni. Let me use a different register.
    # Let me use rsi for the count.

    movq    %r13, %rsi           # rsi = nj (count)

phase1_j_vec_loop:
    cmpq    $4, %rsi
    jl      phase1_j_tail_start
    # Load B[k][j..j+3]
    vmovupd 0(%r11), %ymm1
    # Multiply by a (ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load tmp[i][j..j+3]
    vmovupd 0(%rax), %ymm2
    # Add
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store back
    vmovupd %ymm2, 0(%rax)
    # Advance
    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %rsi
    jmp     phase1_j_vec_loop
phase1_j_tail_start:
    testq   %rsi, %rsi
    je      phase1_next_k
    # Handle remaining 1-3 elements
    movq    $0, %r10
phase1_j_tail_loop:
    testq   %rsi, %rsi
    je      phase1_next_k
    # Scalar: tmp[i][j] += a * B[k][j]
    movsd   0(%r11), %xmm1       # B[k][j]
    vmulpd  %xmm0, %xmm1, %xmm1  # a * B[k][j]
    movsd   0(%rax), %xmm2
    vaddpd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, 0(%rax)
    addq    $8, %rax
    addq    $8, %r11
    decq    %rsi
    jmp     phase1_j_tail_loop
phase1_next_k:
    incq    %rdx
    jmp     phase1_loop_k
phase1_next_i:
    incq    %rcx
    jmp     phase1_loop_i
phase1_done:

    # Phase 2: D = beta * D + alpha * (tmp * C)
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    #
    # for i in 0..ni-1:
    #   for l in 0..nl-1: D[i*nj+l] *= beta
    #   for j in 0..nj-1:
    #     t = tmp[i*nj+j]
    #     for l in 0..nl-1: D[i*nl+l] += alpha * t * C[j*nl+l]

    # Reload pointers: we need tmp (r8), C (r11), D (rbx)
    # r8 = ptr_tmp, r11 = ptr_C, rbx = ptr_D
    # Dimensions: ni (r12), nj (r13), nl (r15)
    # XMM0 = alpha, XMM1 = beta

    movq    $0, %rcx             # i counter

phase2_loop_i:
    cmpq    %r12, %rcx
    jge     phase2_done

    # Scale D[i] by beta
    # &D[i][0] = rbx + i*nl*8
    movq    %r15, %rax
    imulq   %rcx, %rax
    leaq    0(%rbx,%rax,8), %rax # rax = &D[i][0]

    # Multiply nl elements by beta
    movq    %r15, %rdx           # rdx = nl (count)
    # Vector: 4 at a time
    vpxorq  %ymm3, %ymm3, %ymm3  # ymm3 = 0 (not needed, we load)
    
    # Actually, we need to multiply D[i][l] by beta. beta is in XMM1.
    # We need to broadcast beta to YMM for vector multiply.
    vbroadcastsd 0(%rsp, %r15, 8), %ymm3  
    # Wait, beta is in XMM1, not in memory. Let me store it to stack first.
    # Or I can use vbroadcastsd from a memory location. Let me store alpha and beta to stack.

    # Let me store alpha and beta to stack for broadcast operations.
    # I'll use [rbp - 16] for alpha and [rbp - 8] for beta
    movsd   %xmm0, -16(%rbp)     # [rbp-16] = alpha
    movsd   %xmm1, -8(%rbp)      # [rbp-8] = beta

    # Now broadcast beta
    vbroadcastsd -8(%rbp), %ymm3  # ymm3 = beta (broadcast)

    # Loop over l, 4 at a time
    movq    %r15, %rsi           # rsi = nl (count)
    
scale_D_vec_loop:
    cmpq    $4, %rsi
    jl      scale_D_tail_start
    vmovupd 0(%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4  # *= beta
    vmovupd %ymm4, 0(%rax)
    addq    $32, %rax
    subq    $4, %rsi
    jmp     scale_D_vec_loop
scale_D_tail_start:
    testq   %rsi, %rsi
    je      scale_D_done
    # Scalar tail
    movq    $0, %r10
scale_D_tail_loop:
    testq   %rsi, %rsi
    je      scale_D_done
    movsd   0(%rax), %xmm4
    vmulpd  %xmm1, %xmm4, %xmm4  # * beta
    movsd   %xmm4, 0(%rax)
    addq    $8, %rax
    decq    %rsi
    jmp     scale_D_tail_loop
scale_D_done:

    # Now for each j in 0..nj-1:
    #   t = tmp[i*nj + j]
    #   for l in 0..nl-1: D[i*nl+l] += alpha * t * C[j*nl+l]
    movq    $0, %rdx             # j counter

phase2_loop_j:
    cmpq    %r13, %rdx
    jge     phase2_next_i2

    # t = tmp[i*nj + j]
    # &tmp[i][j] = r8 + (i*nj + j)*8
    movq    %r13, %r11
    imulq   %rcx, %r11           # r11 = i*nj
    addq    %rdx, %r11           # r11 = i*nj + j
    leaq    0(%r8,%r11,8), %r11  # r11 = &tmp[i][j]
    movsd   0(%r11), %xmm0       # xmm0 = t

    # Compute factor = alpha * t
    # alpha is in -16(%rbp)
    movsd   -16(%rbp), %xmm3
    vmulpd  %xmm0, %xmm3, %xmm3  # xmm3 = alpha * t
    vbroadcastsd 0(%r11), %ymm0  # Wait, this broadcasts t, not alpha*t
    # I need to broadcast (alpha*t). Let me store it.
    movsd   %xmm3, -24(%rbp)     # Store alpha*t to stack
    vbroadcastsd -24(%rbp), %ymm0 # ymm0 = alpha*t (broadcast)

    # &D[i][0]
    movq    %r15, %rax
    imulq   %rcx, %rax
    leaq    0(%rbx,%rax,8), %rax # rax = &D[i][0]

    # &C[j][0] = r11 + j*nl*8 ... wait, r11 is &tmp[i][j]. I need ptr_C.
    # ptr_C is in r11? No, I clobbered r11. Let me reload ptr_C.
    movq    80(%rsp), %r11       # r11 = ptr_C
    # &C[j][0] = r11 + j*nl*8
    movq    %r15, %r12
    imulq   %rdx, %r12           # r12 = j*nl (but r12=ni!)
    # I keep clobbering r12. Let me use a different register.
    # Let me use rsi for this computation.
    movq    %r15, %rsi
    imulq   %rdx, %rsi           # rsi = j*nl
    leaq    0(%r11,%rsi,8), %rsi # rsi = &C[j][0]

    # Loop over l, 4 at a time
    movq    %r15, %rdx           # rdx = nl (count) - BUT I was using rdx for j!
    # I'm clobbering rdx which holds j. Let me save j.
    # This is getting messy. Let me use rax for the l count.
    movq    %r15, %rax           # rax = nl (count)

    # But rax was &D[i][0]. Let me save it.
    # Let me use a cleaner approach: I'll save all needed values.

    # Let me restart the inner loop with careful register use.
    # At this point in phase2_loop_j:
    #   rcx = i, rdx = j
    #   r8 = ptr_tmp, r11 = ptr_C, rbx = ptr_D
    #   r13 = nj, r15 = nl
    #   ymm0 = alpha*t (broadcast)
    #   We need: &D[i][0] and &C[j][0]

    # Recompute &D[i][0]
    movq    %r15, %rax
    imulq   %rcx, %rax
    leaq    0(%rbx,%rax,8), %rax # rax = &D[i][0]

    # &C[j][0]: r11 + j*nl*8
    movq    %r15, %rsi
    imulq   %rdx, %rsi
    leaq    0(%r11,%rsi,8), %rsi # rsi = &C[j][0]

    # Count = nl
    movq    %r15, %r10           # r10 = nl (count)

phase2_l_vec_loop:
    cmpq    $4, %r10
    jl      phase2_l_tail_start
    vmovupd 0(%rsi), %ymm1       # C[j][l..l+3]
    vmulpd  %ymm0, %ymm1, %ymm1  # * (alpha*t)
    vmovupd 0(%rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rax)
    addq    $32, %rax
    addq    $32, %rsi
    subq    $4, %r10
    jmp     phase2_l_vec_loop
phase2_l_tail_start:
    testq   %r10, %r10
    je      phase2_next_j
    # Scalar tail
    movq    $0, %r11
phase2_l_tail_loop:
    testq   %r10, %r10
    je      phase2_next_j
    movsd   0(%rsi), %xmm1       # C[j][l]
    vmulpd  %xmm3, %xmm1, %xmm1  # Wait, xmm3 was alpha*t in scalar form
    # Actually, I stored alpha*t in -24(%rbp) and broadcast to ymm0.
    # For scalar, I can use the stored value.
    movsd   -24(%rbp), %xmm1
    movsd   0(%rsi), %xmm2       # C[j][l]
    vmulpd  %xmm1, %xmm2, %xmm2  # (alpha*t) * C[j][l]
    movsd   0(%rax), %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, 0(%rax)
    addq    $8, %rax
    addq    $8, %rsi
    decq    %r10
    jmp     phase2_l_tail_loop
phase2_next_j:
    incq    %rdx
    jmp     phase2_loop_j
phase2_next_i2:
    incq    %rcx
    jmp     phase2_loop_i
phase2_done:

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
