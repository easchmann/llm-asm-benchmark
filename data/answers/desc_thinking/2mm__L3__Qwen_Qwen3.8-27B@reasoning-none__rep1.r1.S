.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# rdi = ni, rsi = nj, rdx = nk, rcx = nl
# r8  = alpha, r9 = beta
# [rsp+8]  = tmp
# [rsp+16] = A
# [rsp+24] = B
# [rsp+32] = C
# [rsp+40] = D

# tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl
    movq    %r8, %r10     # alpha (we'll load into xmm later)
    movq    %r9, %r11     # beta (we'll load into xmm later)

    movq    8(%rsp),  %rax   # tmp (after 8 pushes, original [rsp+8] is now at [rsp+8])
    # Wait, let me recalculate the stack.
    # Original stack: [rsp+0]=ret, [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D
    # After 8 pushes, rsp has moved down by 64.
    # So original [rsp+8] is now at [rsp+8+64] = [rsp+72]
    # Let me redo this more carefully.

    # Let me just use the standard approach: save everything to local variables.

    # Actually, let me restart with a cleaner approach.

    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    # Proper setup
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r12      # extra
    pushq   %r13      # extra
    # Let me just allocate a proper frame.

    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Arguments from System V x86-64:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = alpha, %r9 = beta
    # Stack: [rbp+16] = tmp, [rbp+24] = A, [rbp+32] = B, [rbp+40] = C, [rbp+48] = D

    # Save registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl

    movsd   (%r8), %xmm0  # alpha -- wait, r8 IS alpha, not a pointer to it.
    # Actually in the System V calling convention, double arguments are passed in xmm registers.
    # Let me re-read: "double alpha, double beta" - these are passed in xmm0 and xmm1.

    # So: xmm0 = alpha, xmm1 = beta
    # And: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    # Let me restart completely with correct understanding.

    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp

    # OK, completely fresh start. Let me be very careful.

    # System V ABI for x86-64 Linux:
    # Integer/pointer args in: rdi, rsi, rdx, rcx, r8, r9
    # Floating point (double) args in: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7

    # Function: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
    #                    double *tmp, const double *A, const double *B, const double *C, double *D)

    # Parameters in order:
    # ni    -> rdi (integer)
    # nj    -> rsi (integer)
    # nk    -> rdx (integer)
    # nl    -> rcx (integer)
    # alpha -> xmm0 (double)
    # beta  -> xmm1 (double)
    # tmp   -> r8 (pointer)
    # A     -> r9 (pointer)
    # B     -> [stack+8] (pointer)
    # C     -> [stack+16] (pointer)
    # D     -> [stack+24] (pointer)

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp

    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Local variables (on stack, relative to rbp):
    # [rbp-8]  = ni
    # [rbp-16] = nj
    # [rbp-24] = nk
    # [rbp-32] = nl
    # [rbp-40] = tmp
    # [rbp-48] = A
    # [rbp-56] = B
    # [rbp-64] = C
    # [rbp-72] = D

    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -32(%rbp)
    movq    %r8,  -40(%rbp)
    movq    %r9,  -48(%rbp)
    movq    8(%rbp), -56(%rbp)    # B
    movq    16(%rbp), -64(%rbp)   # C
    movq    24(%rbp), -72(%rbp)   # D

    # xmm0 = alpha, xmm1 = beta (keep them, don't clobber)

    # Part 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj

    movq    $0, %r10      # i
.L1_i:
    movq    -8(%rbp), %r14
    cmpq    %r14, %r10
    jge     .L1_done
    movq    $0, %r11      # j
.L1_j:
    movq    -16(%rbp), %r14
    cmpq    %r14, %r11
    jge     .L1_next_i
    xorpd   %xmm2, %xmm2  # accumulator = 0.0
    movq    $0, %rbx      # k
.L1_k:
    movq    -24(%rbp), %r14
    cmpq    %r14, %rbx
    jge     .L1_k_done

    # A[i][k] = A[i * nk + k]
    movq    -24(%rbp), %r14
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -48(%rbp), %r14
    movsd   (%r14, %rcx, 8), %xmm3

    # B[k][j] = B[k * nj + j]
    movq    -16(%rbp), %r14
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -56(%rbp), %r14
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L1_k
.L1_k_done:

    # tmp[i][j] = alpha * accumulator
    mulsd   %xmm0, %xmm2
    movq    -16(%rbp), %r14
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -40(%rbp), %r14
    movsd   %xmm2, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L1_j
.L1_next_i:
    incq    %r10
    jmp     .L1_i
.L1_done:

    # Part 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    # D is ni x nl, tmp is ni x nj, C is nj x nl

    movq    $0, %r10      # i
.L2_i:
    movq    -8(%rbp), %r14
    cmpq    %r14, %r10
    jge     .L2_done
    movq    $0, %r11      # l
.L2_l:
    movq    -32(%rbp), %r14
    cmpq    %r14, %r11
    jge     .L2_next_i
    xorpd   %xmm2, %xmm2  # accumulator = 0.0
    movq    $0, %rbx      # j
.L2_j:
    movq    -16(%rbp), %r14
    cmpq    %r14, %rbx
    jge     .L2_j_done

    # tmp[i][j] = tmp[i * nj + j]
    movq    -16(%rbp), %r14
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %rbx, %rcx
    movq    -40(%rbp), %r14
    movsd   (%r14, %rcx, 8), %xmm3

    # C[j][l] = C[j * nl + l]
    movq    -32(%rbp), %r14
    movq    %rbx, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -64(%rbp), %r14
    movsd   (%r14, %rcx, 8), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rbx
    jmp     .L2_j
.L2_j_done:

    # D[i][l] = beta * D[i][l] + accumulator
    movq    -32(%rbp), %r14
    movq    %r10, %rcx
    imulq   %r14, %rcx
    addq    %r11, %rcx
    movq    -72(%rbp), %r14
    movsd   (%r14, %rcx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rcx, 8)

    incq    %r11
    jmp     .L2_l
.L2_next_i:
    incq    %r10
    jmp     .L2_i
.L2_done:

    # Epilogue
    addq    $48, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

.size mm2, .-mm2
