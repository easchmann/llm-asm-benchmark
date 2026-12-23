# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Arguments (SysV AMD64):
#  rdi = n
#  xmm0 = alpha
#  xmm1 = beta
#  rsi = A
#  rdx = u1
#  rcx = v1
#  r8  = u2
#  r9  = v2
#  (stack) w, x, y, z

    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Save args we need across calls; use callee-saved registers.
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack (6 pushes already = 48 bytes; +8 => 56; plus retaddr 8 =64) keep 16-byte align

    # stack layout on entry (before our pushes):
    #  8(%rsp_orig) = w
    # 16(%rsp_orig) = x
    # 24(%rsp_orig) = y
    # 32(%rsp_orig) = z
    # We've pushed 6 regs (48 bytes) + subq 8 = 56 bytes. Original return address was at 0(%rsp) before pushes.
    # So now at entry to gemver, rsp pointed to retaddr, then args at 8,16,24,32.
    # After our 6 pushes (48) + sub 8 (8) = 56 bytes consumed, so:
    # w is at 56+8 = 64(%rsp)
    # x is at 56+16 = 72(%rsp)
    # y is at 56+24 = 80(%rsp)
    # z is at 56+32 = 88(%rsp)

    movq    64(%rsp), %r10    # w
    movq    72(%rsp), %r11    # x
    movq    80(%rsp), %rbx    # y
    movq    88(%rsp), %rbp    # z

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # u1
    movq    %rcx, %r15        # v1
    # u2 in r8, v2 in r9 - keep as is
    movq    %r8, %rdi         # u2 -> rdi (free up r8)
    movq    %r9, %rsi         # v2 -> rsi (free up r9, rsi)
    # Now:
    # r12 = n, r13 = A, r14 = u1, r15 = v1, rdi = u2, rsi = v2
    # r10 = w, r11 = x, rbx = y, rbp = z
    # xmm0 = alpha, xmm1 = beta

    testq   %r12, %r12
    jle     .Ldone

    # Store alpha/beta to stack for reuse (they might get clobbered by nothing but safe)
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)    # alpha
    movsd   %xmm1, 8(%rsp)    # beta

    # ---------- Loop 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ----------
    xorq    %r8, %r8          # i = 0
.Lloop1_i:
    cmpq    %r12, %r8
    jge     .Lloop1_done

    movsd   (%r14, %r8, 8), %xmm2   # u1[i]
    movsd   (%rdi, %r8, 8), %xmm3   # u2[i]
    vbroadcastsd %xmm2, %ymm2       # broadcast u1[i]
    vbroadcastsd %xmm3, %ymm3       # broadcast u2[i]

    movq    %r8, %r9
    imulq   %r12, %r9               # i*n
    leaq    (%r13, %r9, 8), %r9     # A + i*n (pointer for row i)

    xorq    %rcx, %rcx              # j = 0
    movq    %r12, %rax
    andq    $-4, %rax               # n rounded down to multiple of 4
.Lloop1_j_vec:
    cmpq    %rax, %rcx
    jge     .Lloop1_j_tail
    vmovupd (%r9, %rcx, 8), %ymm4        # A[i*n+j..j+3]
    vmovupd (%r15, %rcx, 8), %ymm5       # v1[j..j+3]
    vmovupd (%rsi, %rcx, 8), %ymm6       # v2[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5          # u1[i]*v1[j]
    vmulpd  %ymm3, %ymm6, %ymm6          # u2[i]*v2[j]
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm4
    vmovupd %ymm4, (%r9, %rcx, 8)
    addq    $4, %rcx
    jmp     .Lloop1_j_vec
.Lloop1_j_tail:
    cmpq    %r12, %rcx
    jge     .Lloop1_j_done
    movsd   (%r9, %rcx, 8), %xmm4
    movsd   (%r15, %rcx, 8), %xmm5
    movsd   (%rsi, %rcx, 8), %xmm6
    mulsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r9, %rcx, 8)
    incq    %rcx
    jmp     .Lloop1_j_tail
.Lloop1_j_done:
    incq    %r8
    jmp     .Lloop1_i
.Lloop1_done:

    # ---------- Loop 2: x[i] += beta * A[j*n+i] * y[j]  (column access) ----------
    movsd   8(%rsp), %xmm1    # reload beta
    xorq    %r8, %r8          # i = 0
.Lloop2_i:
    cmpq    %r12, %r8
    jge     .Lloop2_done

    xorps   %xmm4, %xmm4      # accumulator = 0
    xorq    %rcx, %rcx        # j = 0
.Lloop2_j:
    cmpq    %r12, %rcx
    jge     .Lloop2_j_done
    movq    %rcx, %r9
    imulq   %r12, %r9             # j*n
    addq    %r8, %r9              # j*n + i
    movsd   (%r13, %r9, 8), %xmm5 # A[j*n+i]
    movsd   (%rbx, %rcx, 8), %xmm6 # y[j]
    mulsd   %xmm1, %xmm5          # beta * A[j*n+i]
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    incq    %rcx
    jmp     .Lloop2_j
.Lloop2_j_done:
    movsd   (%r11, %r8, 8), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11, %r8, 8)
    incq    %r8
    jmp     .Lloop2_i
.Lloop2_done:

    # ---------- Loop 3: x[i] += z[i] ----------
    xorq    %r8, %r8
    movq    %r12, %rax
    andq    $-4, %rax
.Lloop3_vec:
    cmpq    %rax, %r8
    jge     .Lloop3_tail
    vmovupd (%r11, %r8, 8), %ymm4
    vmovupd (%rbp, %r8, 8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11, %r8, 8)
    addq    $4, %r8
    jmp     .Lloop3_vec
.Lloop3_tail:
    cmpq    %r12, %r8
    jge     .Lloop3_done
    movsd   (%r11, %r8, 8), %xmm4
    movsd   (%rbp, %r8, 8), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11, %r8, 8)
    incq    %r8
    jmp     .Lloop3_tail
.Lloop3_done:

    # ---------- Loop 4: w[i] += alpha * sum_j A[i*n+j]*x[j] ----------
    movsd   0(%rsp), %xmm0    # reload alpha
    vbroadcastsd %xmm0, %ymm0   # broadcast alpha across ymm0
    xorq    %r8, %r8
.Lloop4_i:
    cmpq    %r12, %r8
    jge     .Lloop4_done

    movq    %r8, %r9
    imulq   %r12, %r9
    leaq    (%r13, %r9, 8), %r9    # A + i*n

    vxorpd  %ymm4, %ymm4, %ymm4    # vector accumulator
    xorq    %rcx, %rcx
    movq    %r12, %rax
    andq    $-4, %rax
.Lloop4_j_vec:
    cmpq    %rax, %rcx
    jge     .Lloop4_j_tail_prep
    vmovupd (%r9, %rcx, 8), %ymm5
    vmovupd (%r11, %rcx, 8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm4
    addq    $4, %rcx
    jmp     .Lloop4_j_vec
.Lloop4_j_tail_prep:
    # horizontal sum of ymm4 into scalar xmm7
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm7
.Lloop4_j_tail:
    cmpq    %r12, %rcx
    jge     .Lloop4_j_done
    movsd   (%r9, %rcx, 8), %xmm5
    movsd   (%r11, %rcx, 8), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    incq    %rcx
    jmp     .Lloop4_j_tail
.Lloop4_j_done:
    mulsd   %xmm0, %xmm7          # alpha * sum  (xmm0 low = alpha)
    movsd   (%r10, %r8, 8), %xmm5
    addsd   %xmm5, %xmm7
    movsd   %xmm7, (%r10, %r8, 8)
    incq    %r8
    jmp     .Lloop4_i
.Lloop4_done:

    addq    $16, %rsp

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
