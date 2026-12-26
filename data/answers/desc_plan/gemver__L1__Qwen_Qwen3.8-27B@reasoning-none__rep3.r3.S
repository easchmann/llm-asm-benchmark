    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V calling convention (x86-64):
# %rdi = n
# %rsi = alpha (double)
# %rdx = beta  (double)
# %rcx = A
# %r8  = u1
# %r9  = v1
# [rsp+0]  = u2
# [rsp+8]  = v2
# [rsp+16] = w
# [rsp+24] = x
# [rsp+32] = y
# [rsp+40] = z

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # Save all arguments to callee-saved or local registers
    # Stack layout after pushes (rsp points to top of pushed r11):
    # [rsp+0]  = r11 (pushed)
    # [rsp+8]  = r10 (pushed)
    # [rsp+16] = r15 (pushed)
    # [rsp+24] = r14 (pushed)
    # [rsp+32] = r13 (pushed)
    # [rsp+40] = r12 (pushed)
    # [rsp+48] = rbp (pushed)
    # [rsp+56] = rbx (pushed)
    # [rsp+64] = subq $32 -> original rsp+0 area
    # Actually after subq $32, the original arguments are at:
    # [rsp+32+0]  = u2  (original [rsp+0])
    # [rsp+32+8]  = v2  (original [rsp+8])
    # [rsp+32+16] = w   (original [rsp+16])
    # [rsp+32+24] = x   (original [rsp+24])
    # [rsp+32+32] = y   (original [rsp+32])
    # [rsp+32+40] = z   (original [rsp+40])
    # But we also pushed 8 registers (64 bytes), so original rsp is at current rsp + 32 (sub) + 64 (pushes) = rsp + 96
    # Wait, let me recalculate.
    # Before function entry, rsp points to the 7th argument (u2).
    # After 8 pushes (64 bytes) and subq $32, rsp has moved down by 96 bytes.
    # So original arguments are at [rsp+96+0], [rsp+96+8], etc.
    # Let me verify: 8 pushes = 64 bytes, subq 32 = 32 bytes, total 96 bytes.
    # So:
    # u2 is at [rsp+96]
    # v2 is at [rsp+96+8] = [rsp+104]
    # w  is at [rsp+96+16] = [rsp+112]
    # x  is at [rsp+96+24] = [rsp+120]
    # y  is at [rsp+96+32] = [rsp+128]
    # z  is at [rsp+96+40] = [rsp+136]

    movq    %rdi, %rbp        # n
    movq    %rcx, %rbx        # A
    movq    %r8,  %r12        # u1
    movq    %r9,  %r13        # v1

    # Load stack arguments
    movq    96(%rsp), %r14    # u2
    movq    104(%rsp), %r15   # v2
    movq    112(%rsp), %r10   # w
    movq    120(%rsp), %r11   # x
    movq    128(%rsp), %r8    # y (reuse r8, u1 already saved to r12)
    movq    136(%rsp), %r9    # z (reuse r9, v1 already saved to r13)

    # Load alpha and beta from %rsi and %rdx (they contain the doubles in XMM registers? No, they're in registers)
    # In System V, double arguments are passed in XMM registers for the first two, or in general registers?
    # Actually, for x86-64 System V, floating point args go in XMM registers.
    # So alpha is in %xmm0, beta is in %xmm1? Let me check.
    # The System V AMD64 ABI says: integer arguments in RDI, RSI, RDX, RCX, R8, R9, then stack.
    # Floating point arguments in XMM0, XMM1, XMM2, ...
    # So: alpha (2nd arg, double) is in XMM0, beta (3rd arg, double) is in XMM1.
    # But RSI and RDX contain the double values as well? No, for FP args, they go in XMM regs.
    # So I should use %xmm0 for alpha and %xmm1 for beta.

    movapd  %xmm0, %xmm4      # save alpha
    movapd  %xmm1, %xmm5      # save beta

    cmpq    $0, %rbp
    je      .Lend

    # ============================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================
    xorl    %eax, %eax        # i = 0
.Lphase1_i:
    cmpq    %rbp, %rax
    jge     .Lphase2

    # Load and broadcast u1[i] and u2[i]
    vbroadcastsd  (%r12,%rax,8), %ymm2
    vbroadcastsd  (%r14,%rax,8), %ymm3

    # Row pointer for A: A + i*n*8
    movq    %rax, %rcx
    imulq   %rbp, %rcx
    leaq    (%rbx,%rcx,8), %rcx   # rcx = A + i*n*8

    xorl    %edx, %edx            # j = 0
.Lphase1_j:
    cmpq    %rbp, %rdx
    jge     .Lphase1_next_i

    # Check if we have at least 8 elements remaining
    movq    %rbp, %r11
    subq    %rdx, %r11
    cmpq    $8, %r11
    jl      .Lphase1_scalar

    vmovupd (%r13,%rdx,8), %ymm4   # v1[j..j+7]
    vmovupd (%r15,%rdx,8), %ymm5   # v2[j..j+7]

    vmulpd  %ymm4, %ymm2, %ymm6   # u1[i] * v1[j..]
    vmulpd  %ymm5, %ymm3, %ymm7   # u2[i] * v2[j..]
    vaddpd  %ymm6, %ymm7, %ymm7   # sum

    vmovupd (%rcx,%rdx,8), %ymm8  # A[i][j..j+7]
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%rdx,8)

    addq    $8, %rdx
    jmp     .Lphase1_j

.Lphase1_scalar:
    # Handle remaining elements scalar
    cmpq    %rbp, %rdx
    jge     .Lphase1_next_i

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd   (%r13,%rdx,8), %xmm0
    mulsd   %xmm2, %xmm0          # u1[i] * v1[j] (xmm2 has broadcast scalar in low 64 bits)
    movsd   (%r15,%rdx,8), %xmm1
    mulsd   %xmm3, %xmm1          # u2[i] * v2[j]
    addsd   %xmm1, %xmm0

    addsd   %xmm0, (%rcx,%rdx,8)

    addq    $1, %rdx
    jmp     .Lphase1_j

.Lphase1_next_i:
    addq    $1, %rax
    jmp     .Lphase1_i

    # ============================================
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ============================================
    # For each i, compute dot product of column i of A with y
.Lphase2:
    xorl    %eax, %eax            # i = 0
.Lphase2_i:
    cmpq    %rbp, %rax
    jge     .Lphase3

    xorpd   %xmm0, %xmm0          # accumulator s = 0
    xorl    %ecx, %ecx            # j = 0
.Lphase2_j:
    cmpq    %rbp, %rcx
    jge     .Lphase2_dot_done

    # A[j*n + i] = A_base + j*n*8 + i*8
    movq    %rcx, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %rdx
    addq    %rax, %rdx             # rdx = A + j*n*8 + i*8

    movsd   (%rdx), %xmm1
    mulsd   (%r8,%rcx,8), %xmm1   # * y[j]
    addsd   %xmm1, %xmm0

    addq    $1, %rcx
    jmp     .Lphase2_j

.Lphase2_dot_done:
    # x[i] += beta * s
    mulsd   %xmm5, %xmm0          # beta * s
    addsd   %xmm0, (%r11,%rax,8)  # x[i] += ...

    addq    $1, %rax
    jmp     .Lphase2_i

    # ============================================
    # Phase 3: x[i] += z[i]
    # ============================================
.Lphase3:
    xorl    %eax, %eax
.Lphase3_loop:
    cmpq    %rbp, %rax
    jge     .Lphase4

    movsd   (%r9,%rax,8), %xmm0
    addsd   %xmm0, (%r11,%rax,8)   # x[i] += z[i]
    addq    $1, %rax
    jmp     .Lphase3_loop

    # ============================================
    # Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ============================================
.Lphase4:
    xorl    %eax, %eax            # i = 0
.Lphase4_i:
    cmpq    %rbp, %rax
    jge     .Lend

    xorpd   %xmm0, %xmm0          # accumulator s = 0
    xorl    %ecx, %ecx            # j = 0

    # Row pointer: A + i*n*8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %rdx

.Lphase4_j:
    cmpq    %rbp, %rcx
    jge     .Lphase4_dot_done

    movsd   (%rdx,%rcx,8), %xmm1   # A[i][j]
    mulsd   (%r11,%rcx,8), %xmm1  # * x[j]
    addsd   %xmm1, %xmm0

    addq    $1, %rcx
    jmp     .Lphase4_j

.Lphase4_dot_done:
    mulsd   %xmm4, %xmm0          # alpha * s
    addsd   %xmm0, (%r10,%rax,8)  # w[i] += ...

    addq    $1, %rax
    jmp     .Lphase4_i

.Lend:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
