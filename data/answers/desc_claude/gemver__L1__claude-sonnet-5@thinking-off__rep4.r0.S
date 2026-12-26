# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Args (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack: w, x, y, z
#
# We need to use many registers, so we'll stash things on stack / move to
# callee-saved registers as needed.

    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved regs we need
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    # stack alignment: 6 pushes = 48 bytes, plus return addr 8 = 56 before pushes... 
    # Let's just reserve space for locals, keep 16-byte alignment overall.
    sub $8, %rsp   # align stack (6 pushes*8=48 + ret 8 = 56 -> +8 =64, divisible by16)

    # Load stack args (w, x, y, z) - note original stack args are at
    # [rbp-relative] after our pushes/sub; compute offset from rsp.
    # Original incoming stack (before our prologue) had:
    #   [rsp+0]  = return address
    #   [rsp+8]  = w
    #   [rsp+16] = x
    #   [rsp+24] = y
    #   [rsp+32] = z
    # After 6 pushes (48 bytes) + sub 8 (8 bytes) = 56 bytes added to rsp.
    # So now: original_rsp = current_rsp + 56
    # w at original_rsp+8  => current_rsp+56+8 = current_rsp+64
    # x at original_rsp+16 => current_rsp+72
    # y at original_rsp+24 => current_rsp+80
    # z at original_rsp+32 => current_rsp+88

    movq 64(%rsp), %r10   # w
    movq 72(%rsp), %r11   # x
    movq 80(%rsp), %rbx   # y
    movq 88(%rsp), %r13   # z

    # Save n, alpha, beta, A, u1, v1, u2, v2 into stable registers
    movq %rdi, %r14        # n
    movq %rsi, %r15        # A
    movq %rdx, %rbp        # u1
    # v1 in rcx, u2 in r8, v2 in r9 - keep as is for now but we need more regs
    # We'll store alpha/beta in xmm registers persistently (callee-saved not needed for xmm
    # in SysV, but xmm0/xmm1 may be clobbered by our math - use separate regs)
    movsd %xmm0, %xmm8    # alpha
    movsd %xmm1, %xmm9    # beta

    # Now we have:
    # r14 = n, r15 = A, rbp = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, rbx = y, r13 = z
    # xmm8 = alpha, xmm9 = beta

    testq %r14, %r14
    jle .Ldone

    # ---------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ---------------------------------------------------------
    xorq %rax, %rax         # i = 0
.Lstep1_i:
    cmpq %r14, %rax
    jge .Lstep1_done

    movsd (%rbp,%rax,8), %xmm2   # u1[i]
    movsd (%r8,%rax,8), %xmm3    # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    movq %rax, %r12
    imulq %r14, %r12             # i*n
    leaq (%r15,%r12,8), %r12     # row pointer A + i*n*8

    xorq %rdx, %rdx              # j = 0
    movq %r14, %rsi
    andq $-4, %rsi                # n rounded down to multiple of 4

.Lstep1_j_vec:
    cmpq %rsi, %rdx
    jge .Lstep1_j_tail
    vmovupd (%rcx,%rdx,8), %ymm4   # v1[j..j+3]
    vmovupd (%r9,%rdx,8), %ymm5    # v2[j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd (%r12,%rdx,8), %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r12,%rdx,8)
    addq $4, %rdx
    jmp .Lstep1_j_vec

.Lstep1_j_tail:
    cmpq %r14, %rdx
    jge .Lstep1_j_done
    movsd (%rcx,%rdx,8), %xmm4
    movsd (%r9,%rdx,8), %xmm5
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd (%r12,%rdx,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r12,%rdx,8)
    incq %rdx
    jmp .Lstep1_j_tail

.Lstep1_j_done:
    incq %rax
    jmp .Lstep1_i

.Lstep1_done:

    # ---------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # Step 3: x[i] += z[i]
    # Combine: for each i compute sum, scale by beta, add z[i], add to x[i]
    # Access pattern A[j][i] is column access -> stride n. Loop i outer, j inner
    # with scalar accumulation (no good vectorization due to stride), that's fine
    # since this is O(n^2) anyway.
    # ---------------------------------------------------------
    xorq %rax, %rax              # i = 0
.Lstep2_i:
    cmpq %r14, %rax
    jge .Lstep2_done

    xorpd %xmm4, %xmm4           # sum accumulator (scalar)
    xorq %rdx, %rdx              # j = 0

    # vector accumulation using gather-like manual loads (stride n*8), 
    # we'll just do scalar loop since stride access doesn't vectorize well.
.Lstep2_j:
    cmpq %r14, %rdx
    jge .Lstep2_j_done
    movq %rdx, %r12
    imulq %r14, %r12
    addq %rax, %r12
    movsd (%r15,%r12,8), %xmm5    # A[j][i]
    movsd (%rbx,%rdx,8), %xmm6    # y[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    incq %rdx
    jmp .Lstep2_j

.Lstep2_j_done:
    mulsd %xmm9, %xmm4            # * beta
    movsd (%r13,%rax,8), %xmm5    # z[i]
    addsd %xmm5, %xmm4
    movsd (%r11,%rax,8), %xmm6    # x[i]
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r11,%rax,8)

    incq %rax
    jmp .Lstep2_i

.Lstep2_done:

    # ---------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # Row access, contiguous -> vectorize inner loop
    # ---------------------------------------------------------
    xorq %rax, %rax              # i = 0
.Lstep4_i:
    cmpq %r14, %rax
    jge .Lstep4_done

    movq %rax, %r12
    imulq %r14, %r12
    leaq (%r15,%r12,8), %r12     # row pointer

    vxorpd %ymm4, %ymm4, %ymm4    # vector accumulator
    xorpd %xmm5, %xmm5            # scalar accumulator (tail)

    xorq %rdx, %rdx
    movq %r14, %rsi
    andq $-4, %rsi

.Lstep4_j_vec:
    cmpq %rsi, %rdx
    jge .Lstep4_j_tail
    vmovupd (%r12,%rdx,8), %ymm6
    vmovupd (%r11,%rdx,8), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    addq $4, %rdx
    jmp .Lstep4_j_vec

.Lstep4_j_tail:
    # horizontal sum of ymm4 into xmm5-accumulated scalar
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4     # xmm4 = low128 + high128 (2 doubles)
    haddpd %xmm4, %xmm4            # sum the 2 doubles
    addsd %xmm4, %xmm5

.Lstep4_j_tail_loop:
    cmpq %r14, %rdx
    jge .Lstep4_j_done
    movsd (%r12,%rdx,8), %xmm6
    movsd (%r11,%rdx,8), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    incq %rdx
    jmp .Lstep4_j_tail_loop

.Lstep4_j_done:
    mulsd %xmm8, %xmm5             # * alpha
    movsd (%r10,%rax,8), %xmm6     # w[i]
    addsd %xmm5, %xmm6
    movsd %xmm6, (%r10,%rax,8)

    incq %rax
    jmp .Lstep4_i

.Lstep4_done:

.Ldone:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gemver, .-gemver
