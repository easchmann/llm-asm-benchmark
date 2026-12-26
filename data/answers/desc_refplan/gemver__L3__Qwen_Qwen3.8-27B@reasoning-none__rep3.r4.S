# x86-64 AT&T syntax, Linux System V ABI
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# On entry:
#   rdi = n
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   xmm0 = alpha
#   xmm1 = beta
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

.section .text
.globl gemver
.type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp            # extra space for alpha, beta

    # Stack layout after pushes:
    # [rsp]     = unused (16 bytes)
    # [rsp+16]  = alpha (saved)
    # [rsp+24]  = beta  (saved)
    # [rsp+32]  = w
    # [rsp+40]  = x
    # [rsp+48]  = y
    # [rsp+56]  = z

    movsd   %xmm0, 16(%rsp)      # save alpha
    movsd   %xmm1, 24(%rsp)      # save beta

    movq    32(%rsp), %r10       # w
    movq    40(%rsp), %r11       # x
    movq    48(%rsp), %rbx       # y
    movq    56(%rsp), %r12       # z

    movq    %rdi, %r14           # r14 = n
    movq    %rsi, %r13           # r13 = A
    movq    %rdx, %r15           # r15 = u1
    movq    %rcx, %r12           # r12 = v1... wait, r12 is z
    # Let me use different registers. I'll save v1 and v2 to rdx and r8.
    # But rdx and r8 are already used for u1 and u2.
    # Let me use rdx for v1 and r8 for v2, and reload u1, u2 as needed.
    # Actually, I can just keep u1 in r15, v1 in rdx, u2 in rcx, v2 in r8.
    # Let me reorganize:
    # r13 = A, r14 = n, r15 = u1, rdx = v1, rcx = u2, r8 = v2
    # r10 = w, r11 = x, rbx = y, r12 = z
    # Free: rax, rdi, rsi

    movq    %rcx, %rdx           # rdx = v1
    movq    %r8, %rcx            # rcx = u2
    movq    %r9, %r8             # r8 = v2
    # Now: r15=u1, rdx=v1, rcx=u2, r8=v2

    # Compute 8*n for row stride
    movq    %r14, %rdi
    shlq    $3, %rdi             # rdi = 8*n (bytes)

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorl    %eax, %eax           # i = 0

.Lstep1_outer:
    cmpl    %r14d, %eax
    jge     .Lstep1_done

    # Load u1[i] and u2[i]
    leaq    (,%rax,8), %rsi
    movsd   (%r15,%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4    # ymm4 = u1[i]
    leaq    (,%rax,8), %rsi
    movsd   (%rcx,%rsi), %xmm5
    vbroadcastsd %xmm5, %ymm5    # ymm5 = u2[i]

    # Row base: A + i*8*n
    leaq    (,%rax,8), %rsi
    imulq   %rdi, %rsi, %rsi     # rsi = i*8*n
    addq    %r13, %rsi           # rsi = A row start

    # Inner loop: j = 0, 4, 8, ... up to n
    xorl    %ecx, %ecx           # j = 0 (in double units)

.Lstep1_inner:
    cmpl    %r14d, %ecx
    jge     .Lstep1_inner_done

    # Vector part: process 4 doubles if possible
    movq    %r14, %rdi
    subq    %rcx, %rdi           # rdi = n - j
    cmpq    $4, %rdi
    jle     .Lstep1_scalar

    leaq    (,%rcx,8), %rsi
    addq    %rdx, %rsi           # rsi = v1 + j*8
    leaq    (,%rcx,8), %rsi
    addq    %r8, %rsi            # rsi = v2 + j*8... wait, this overwrites rsi
    # I need separate pointers. Let me use rax for v1 offset and rdx for v2 offset.
    # Actually, let me just compute the addresses properly.

    # Let me reload the row pointer and use rax for column offset
    movq    %r13, %rsi
    leaq    (,%rax,8), %rax
    imulq   %rdi, %rax, %rax     # rax = i*8*n... but I need the row base
    # This is getting complicated. Let me use a cleaner approach.

    # Row base is in rsi (A + i*8*n), column offset is ecx*8
    # A[i][j] is at rsi + ecx*8
    # v1[j] is at rdx + ecx*8
    # v2[j] is at r8 + ecx*8

    leaq    (,%rcx,8), %rax      # rax = j*8
    vmovupd 0(%rsi,%rax), %ymm0  # A[i][j..j+3]
    vmovupd 0(%rdx,%rax), %ymm1  # v1[j..j+3]
    vmovupd 0(%r8,%rax), %ymm2   # v2[j..j+3]

    vmulpd  %ymm1, %ymm4, %ymm3  # ymm3 = u1[i] * v1[j..j+3]
    vaddpd  %ymm0, %ymm3, %ymm0  # ymm0 = A[i][j..j+3] + u1[i]*v1[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm3  # ymm3 = u2[i] * v2[j..j+3]
    vaddpd  %ymm0, %ymm3, %ymm0  # ymm0 += u2[i]*v2[j..j+3]
    vmovupd %ymm0, 0(%rsi,%rax)  # Store back to A

    addl    $4, %ecx
    jmp     .Lstep1_inner

.Lstep1_scalar:
    testq   %rdi, %rdi
    je      .Lstep1_inner_done

    leaq    (,%rcx,8), %rax      # rax = j*8
    movsd   0(%rsi,%rax), %xmm0  # A[i][j]
    movsd   0(%rdx,%rax), %xmm1  # v1[j]
    vmulsd  %xmm4, %xmm1, %xmm1  # u1[i] * v1[j]
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   0(%r8,%rax), %xmm1   # v2[j]
    vmulsd  %xmm5, %xmm1, %xmm1  # u2[i] * v2[j]
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   %xmm0, 0(%rsi,%rax)

    addl    $1, %ecx
    jmp     .Lstep1_inner

.Lstep1_inner_done:
    addl    $1, %eax
    jmp     .Lstep1_outer

.Lstep1_done:
    # ============================================================
    # Step 2: x += beta * A^T y
    # For each row r: x[c] += beta * y[r] * A[r][c]
    # ============================================================
    xorl    %eax, %eax           # r = 0

.Lstep2_outer:
    cmpl    %r14d, %eax
    jge     .Lstep2_done

    # Load y[r], multiply by beta, broadcast
    leaq    (,%rax,8), %rsi
    movsd   (%rbx,%rsi), %xmm4   # xmm4 = y[r]
    movsd   24(%rsp), %xmm5      # xmm5 = beta
    vmulsd  %xmm5, %xmm4, %xmm4  # xmm4 = beta * y[r]
    vbroadcastsd %xmm4, %ymm4    # ymm4 = beta * y[r]

    # Row base: A + r*8*n
    movq    %r13, %rsi
    leaq    (,%rax,8), %rax
    imulq   %rdi, %rax, %rax     # rax = r*8*n
    addq    %r13, %rax           # rax = A row r start
    movq    %rax, %rsi           # rsi = A row r start

    # Inner loop: for each c
    xorl    %ecx, %ecx           # c = 0

.Lstep2_inner:
    cmpl    %r14d, %ecx
    jge     .Lstep2_inner_done

    # Vector part
    movq    %r14, %rdi
    subq    %rcx, %rdi           # n - c
    cmpq    $4, %rdi
    jle     .Lstep2_scalar

    leaq    (,%rcx,8), %rax      # rax = c*8
    vmovupd 0(%rsi,%rax), %ymm0  # A[r][c..c+3]
    vmulpd  %ymm4, %ymm0, %ymm0  # ymm0 = beta*y[r] * A[r][c..c+3]
    leaq    (,%rcx,8), %rax
    vmovupd 0(%r11,%rax), %ymm1  # x[c..c+3]
    vaddpd  %ymm1, %ymm0, %ymm0  # x[c..c+3] += ...
    vmovupd %ymm0, 0(%r11,%rax)

    addl    $4, %ecx
    jmp     .Lstep2_inner

.Lstep2_scalar:
    testq   %rdi, %rdi
    je      .Lstep2_inner_done

    leaq    (,%rcx,8), %rax      # rax = c*8
    movsd   0(%rsi,%rax), %xmm0  # A[r][c]
    vmulsd  %xmm4, %xmm0, %xmm0  # beta*y[r] * A[r][c]
    movsd   0(%r11,%rax), %xmm1  # x[c]
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, 0(%r11,%rax)

    addl    $1, %ecx
    jmp     .Lstep2_inner

.Lstep2_inner_done:
    addl    $1, %eax
    jmp     .Lstep2_outer

.Lstep2_done:
    # ============================================================
    # Step 3: x += z
    # ============================================================
    xorl    %ecx, %ecx           # c = 0

.Lstep3:
    cmpl    %r14d, %ecx
    jge     .Lstep3_done

    movq    %r14, %rdi
    subq    %rcx, %rdi           # n - c
    cmpq    $4, %rdi
    jle     .Lstep3_scalar

    leaq    (,%rcx,8), %rax      # rax = c*8
    vmovupd 0(%r11,%rax), %ymm0  # x[c..c+3]
    vmovupd 0(%r12,%rax), %ymm1  # z[c..c+3]
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, 0(%r11,%rax)

    addl    $4, %ecx
    jmp     .Lstep3

.Lstep3_scalar:
    testq   %rdi, %rdi
    je      .Lstep3_done

    leaq    (,%rcx,8), %rax      # rax = c*8
    movsd   0(%r11,%rax), %xmm0  # x[c]
    movsd   0(%r12,%rax), %xmm1  # z[c]
    vaddsd  %xmm0, %xmm1, %xmm0
    movsd   %xmm0, 0(%r11,%rax)

    addl    $1, %ecx
    jmp     .Lstep3

.Lstep3_done:
    # ============================================================
    # Step 4: w += alpha * A * x
    # w[i] += alpha * dot(A[i][:], x)
    # ============================================================
    xorl    %eax, %eax           # i = 0

.Lstep4_outer:
    cmpl    %r14d, %eax
    jge     .Lstep4_done

    # Row base: A + i*8*n
    movq    %r13, %rsi
    leaq    (,%rax,8), %rax
    imulq   %rdi, %rax, %rax     # rax = i*8*n
    addq    %r13, %rax           # rax = A row i start
    movq    %rax, %rsi           # rsi = A row i start

    # Compute dot product
    xorl    %ecx, %ecx           # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = 0.0 (accumulator)
    vxorpd  %xmm1, %xmm1, %xmm1  # xmm1 = 0.0 (scalar accumulator)

.Lstep4_inner:
    cmpl    %r14d, %ecx
    jge     .Lstep4_inner_done

    movq    %r14, %rdi
    subq    %rcx, %rdi           # n - j
    cmpq    $4, %rdi
    jle     .Lstep4_scalar

    leaq    (,%rcx,8), %rax      # rax = j*8
    vmovupd 0(%r11,%rax), %ymm1  # x[j..j+3]... but xmm1 is used for scalar
    # Let me use ymm2 for x
    vmovupd 0(%r11,%rax), %ymm2  # x[j..j+3]
    vmulpd  %ymm2, 0(%rsi,%rax), %ymm3  # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0  # accumulate

    addl    $4, %ecx
    jmp     .Lstep4_inner

.Lstep4_scalar:
    testq   %rdi, %rdi
    je      .Lstep4_inner_done

    leaq    (,%rcx,8), %rax      # rax = j*8
    movsd   0(%rsi,%rax), %xmm2  # A[i][j]
    movsd   0(%r11,%rax), %xmm3  # x[j]
    vmulsd  %xmm2, %xmm3, %xmm2  # A[i][j] * x[j]
    vaddsd  %xmm1, %xmm2, %xmm1  # accumulate in xmm1

    addl    $1, %ecx
    jmp     .Lstep4_inner

.Lstep4_inner_done:
    # Reduce ymm0: sum all 4 lanes
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0  # xmm0 = [a+c, b+d]
    vmovhlps %xmm0, %xmm2, %xmm2  # xmm2 = [a+c, a+c]
    vaddpd  %xmm0, %xmm2, %xmm0  # xmm0 = [sum, sum]
    # xmm0[0] = sum
    vaddsd  %xmm1, %xmm0, %xmm0  # Add scalar tail contribution

    # w[i] += alpha * dot
    movsd   16(%rsp), %xmm1      # xmm1 = alpha
    vmulsd  %xmm0, %xmm1, %xmm1  # xmm1 = alpha * dot
    leaq    (,%eax,8), %rax      # rax = i*8
    movsd   0(%r10,%rax), %xmm2  # w[i]
    vaddsd  %xmm2, %xmm1, %xmm2
    movsd   %xmm2, 0(%r10,%rax)

    addl    $1, %eax
    jmp     .Lstep4_outer

.Lstep4_done:
    # Epilogue
    addq    $16, %rsp            # undo subq $16
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
.section .note.GNU-stack, "", @progbits
