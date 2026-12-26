.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V x86-64 ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   [rsp+8]  = B
#   [rsp+16] = C
#   [rsp+24] = D

# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Store arguments to local variables on stack
    # [rbp-40] = ni
    # [rbp-48] = nj
    # [rbp-56] = nk
    # [rbp-64] = nl
    # [rbp-72] = tmp
    # [rbp-80] = A
    # [rbp-88] = B
    # [rbp-96] = C
    # [rbp-104] = D
    # [rbp-112] = alpha
    # [rbp-120] = beta

    movq    %rdi, -40(%rbp)
    movq    %rsi, -48(%rbp)
    movq    %rdx, -56(%rbp)
    movq    %rcx, -64(%rbp)
    movq    %r8,  -72(%rbp)
    movq    %r9,  -80(%rbp)
    # Arguments on stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    # Since we pushed rbp and subq $32, rsp is at rbp-32
    # So [rsp+8] = [rbp-32+8] = [rbp-24]
    # [rsp+16] = [rbp-32+16] = [rbp-16]
    # [rsp+24] = [rbp-32+24] = [rbp-8]
    movq    8(%rbp), -88(%rbp)     # B - wait, let me recalculate

    # Actually, let me recalculate the stack offsets.
    # At function entry, rsp points to the return address.
    # Arguments beyond the first 6 are on the stack at rsp+8, rsp+16, rsp+24.
    # After `pushq %rbp`, rsp is decremented by 8.
    # After `subq $32, %rsp`, rsp is further decremented by 32.
    # So the original [rsp+8] is now at [rsp+8+32+8] = [rsp+48] relative to new rsp?
    # Let me think again.
    
    # At entry: rsp -> [return address], rsp+8 -> B, rsp+16 -> C, rsp+24 -> D
    # After pushq %rbp: rsp = old_rsp - 8, rbp = old_rsp
    #   So old_rsp = rbp, old_rsp+8 = rbp+8 = B, etc.
    # After subq $32, %rsp: rsp = rbp - 32
    #   So rbp+8 = rsp+40, rbp+16 = rsp+48, rbp+24 = rsp+56
    
    # But we also pushed 7 more registers, so rsp = rbp - 32 - 56 = rbp - 88
    # So rbp+8 = rsp + 88 + 8 = rsp + 96 = B
    # rbp+16 = rsp + 88 + 16 = rsp + 104 = C
    # rbp+24 = rsp + 88 + 24 = rsp + 112 = D
    
    # However, it's cleaner to load them before pushing the extra registers.
    # Let me restructure to load B, C, D right after the prologue.

    # I'll restart the approach to be cleaner.

    # Let me just fix the immediate issue: use correct addressing.
    # The original code used movq 8(%rbp) etc., but after all the pushes,
    # the stack layout is different. Let me just load B, C, D before pushing
    # the extra registers.

    # Actually, the simplest fix: load B, C, D from the stack BEFORE pushing
    # the extra registers, or compute the correct offsets.

    # Let me redo this more carefully.

    # I'll just load B, C, D into registers before the extra pushes.

    # Restart with a cleaner approach:

    # Let me rewrite the whole thing properly.

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Load B, C, D from stack (before any more pushes)
    # At this point: rsp = rbp - 32
    # Original rsp (at entry) = rbp
    # B is at rbp+8, C is at rbp+16, D is at rbp+24
    movq    8(%rbp), %r10      # B
    movq    16(%rbp), %r11     # C
    movq    24(%rbp), %r12     # D

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9

    # Store scalar arguments to local variables
    movq    %rdi, -40(%rbp)   # ni
    movq    %rsi, -48(%rbp)   # nj
    movq    %rdx, -56(%rbp)   # nk
    movq    %rcx, -64(%rbp)   # nl
    movq    %r8,  -72(%rbp)   # tmp (before we overwrite r8)
    movq    %r9,  -80(%rbp)   # A (before we overwrite r9)

    # Wait, we already pushed r8 and r9, so their values are preserved.
    # But we need to save the original r8 and r9 values.
    # Let me save them before pushing.

    # I'm overcomplicating this. Let me just use a cleaner structure.

    # Clean restart:

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp

    # Save arguments to local slots
    movq    %rdi, -40(%rbp)   # ni
    movq    %rsi, -48(%rbp)   # nj
    movq    %rdx, -56(%rbp)   # nk
    movq    %rcx, -64(%rbp)   # nl
    movq    %r8,  -72(%rbp)   # tmp
    movq    %r9,  -80(%rbp)   # A
    movq    8(%rbp), -88(%rbp)   # B
    movq    16(%rbp), -96(%rbp)  # C
    movq    24(%rbp), -104(%rbp) # D
    movsd   %xmm0, -112(%rbp)    # alpha
    movsd   %xmm1, -120(%rbp)    # beta

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    movq    $0, %r10          # i
.L1_i:
    movq    -40(%rbp), %r14   # ni
    cmpq    %r14, %r10
    jge     .L1_done
    movq    $0, %r11          # j
.L1_j:
    movq    -48(%rbp), %r14   # nj
    cmpq    %r14, %r11
    jge     .L1_next_i
    xorpd   %xmm2, %xmm2      # accumulator = 0.0
    movq    $0, %rbx          # k
.L1_k:
    movq    -56(%rbp), %r14   # nk
    cmpq    %r14, %rbx
    jge     .L1_k_done

    # A[i][k] = A[i * nk + k]
    movq    -56(%rbp), %r14   # nk
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -80(%rbp), %r14   # A
    movsd   (%r14, %rcx, 8), %xmm3

    # B[k][j] = B[k * nj + j]
    movq    -48(%rbp), %r14   # nj
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -88(%rbp), %r14   # B
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L1_k
.L1_k_done:

    # tmp[i][j] = alpha * accumulator
    movsd   -112(%rbp), %xmm0 # alpha
    mulsd   %xmm0, %xmm2
    movq    -48(%rbp), %r14   # nj
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -72(%rbp), %r14   # tmp
    movsd   %xmm2, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L1_j
.L1_next_i:
    incq    %r10
    jmp     .L1_i
.L1_done:

    # Part 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    movq    $0, %r10          # i
.L2_i:
    movq    -40(%rbp), %r14   # ni
    cmpq    %r14, %r10
    jge     .L2_done
    movq    $0, %r11          # l
.L2_l:
    movq    -64(%rbp), %r14   # nl
    cmpq    %r14, %r11
    jge     .L2_next_i
    xorpd   %xmm2, %xmm2      # accumulator = 0.0
    movq    $0, %rbx          # j
.L2_j:
    movq    -48(%rbp), %r14   # nj
    cmpq    %r14, %rbx
    jge     .L2_j_done

    # tmp[i][j] = tmp[i * nj + j]
    movq    -48(%rbp), %r14   # nj
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -72(%rbp), %r14   # tmp
    movsd   (%r14, %rcx, 8), %xmm3

    # C[j][l] = C[j * nl + l]
    movq    -64(%rbp), %r14   # nl
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -96(%rbp), %r14   # C
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L2_j
.L2_j_done:

    # D[i][l] = beta * D[i][l] + accumulator
    movq    -64(%rbp), %r14   # nl
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -104(%rbp), %r14  # D
    movsd   (%r14, %rcx, 8), %xmm3
    movsd   -120(%rbp), %xmm0 # beta
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L2_l
.L2_next_i:
    incq    %r10
    jmp     .L2_i
.L2_done:

    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $48, %rsp
    popq    %rbp
    ret

.size mm2, .-mm2
