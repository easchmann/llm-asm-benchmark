.text
.globl gemver
.type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (w, x, y, z) after 40 bytes of pushes
    movq    48(%rsp), %r10        # w
    movq    56(%rsp), %r11        # x
    movq    64(%rsp), %rbx        # y
    movq    72(%rsp), %r12        # z

    # Registers on entry:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # xmm0 = alpha, xmm1 = beta

    # Compute row_stride = n * 8 (bytes) in r10 (temporary for step 1)
    movq    %rdi, %r15            # r15 = n
    movq    %rdi, %r10
    salq    $3, %r10              # r10 = row_stride
    andq    $-4, %r15             # r15 = n_rounded (multiple of 4)

    # ------------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    movq    %rsi, %r13            # r13 = current row of A
    xorq    %r14, %r14            # r14 = row index i = 0

.Lrow1:
    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm2, %ymm2     # ymm2 = u1[i]
    vbroadcastsd %xmm3, %ymm3     # ymm3 = u2[i]

    xorl    %eax, %eax            # column index j = 0

.Lvec1:
    vmovupd (%rcx,%rax,8), %ymm4  # load v1[j..j+3]
    vmovupd (%r9,%rax,8), %ymm5   # load v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4   # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5   # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4   # u1*v1 + u2*v2
    vmovupd (%r13,%rax,8), %ymm5  # load A[i][j..j+3]
    vaddpd  %ymm4, %ymm5, %ymm5   # A + ...
    vmovupd %ymm5, (%r13,%rax,8)  # store back
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lvec1

    # Scalar tail for remaining columns
    movq    %r15, %rax
.Lscalar1:
    cmpq    %rdi, %rax
    jge     .Lscalar1_done
    vmovsd  (%rcx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lscalar1
.Lscalar1_done:

    addq    %r10, %r13            # advance to next row
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Lrow1

    # ------------------------------------------------------------------
    # Step 2: x += beta * A^T * y   (using updated A)
    # ------------------------------------------------------------------
    movq    %rsi, %r13            # reset current row to A
    xorq    %r14, %r14            # row index r = 0

.Lrow2:
    vmovsd  (%rbx,%r14,8), %xmm2  # y[r]
    vmulsd  %xmm1, %xmm2, %xmm2   # beta * y[r]
    vbroadcastsd %xmm2, %ymm2     # broadcast to ymm2

    xorl    %eax, %eax            # column index c = 0

.Lvec2:
    vmovupd (%r11,%rax,8), %ymm3  # load x[c..c+3]
    vmovupd (%r13,%rax,8), %ymm4  # load A[r][c..c+3]
    vmulpd  %ymm2, %ymm4, %ymm4   # (beta*y[r]) * A[r][c]
    vaddpd  %ymm4, %ymm3, %ymm3   # x += ...
    vmovupd %ymm3, (%r11,%rax,8)  # store x
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lvec2

    movq    %r15, %rax
.Lscalar2:
    cmpq    %rdi, %rax
    jge     .Lscalar2_done
    vmovsd  (%r11,%rax,8), %xmm3
    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)
    incq    %rax
    jmp     .Lscalar2
.Lscalar2_done:

    addq    %r10, %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Lrow2

    # ------------------------------------------------------------------
    # Step 3: x += z
    # ------------------------------------------------------------------
    xorl    %eax, %eax
.Lvec3:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lvec3

    movq    %r15, %rax
.Lscalar3:
    cmpq    %rdi, %rax
    jge     .Lscalar3_done
    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lscalar3
.Lscalar3_done:

    # ------------------------------------------------------------------
    # Step 4: w += alpha * A * x
    # ------------------------------------------------------------------
    movq    48(%rsp), %r10        # reload w
    movq    %rdi, %r12
    salq    $3, %r12              # r12 = row_stride
    movq    %rsi, %r13            # current row of A
    xorq    %r14, %r14            # row index i = 0

.Lrow4:
    vxorpd  %ymm4, %ymm4, %ymm4   # accumulator = 0
    xorl    %eax, %eax

.Lvec4:
    vmovupd (%r13,%rax,8), %ymm5  # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm6  # x[j..j+3]
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lvec4

    # Horizontal sum of ymm4 (4 doubles)
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vpermilpd $1, %xmm4, %xmm5    # swap the two doubles
    vaddsd  %xmm5, %xmm4, %xmm4   # xmm4[0] = sum
    vmovsd  %xmm4, %xmm5          # dot product in xmm5

    # Scalar tail
    movq    %r15, %rax
.Lscalar4:
    cmpq    %rdi, %rax
    jge     .Lscalar4_done
    vmovsd  (%r13,%rax,8), %xmm6
    vmovsd  (%r11,%rax,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    incq    %rax
    jmp     .Lscalar4
.Lscalar4_done:

    vmulsd  %xmm0, %xmm5, %xmm5   # alpha * dot
    leaq    (%r10,%r14,8), %rax   # address of w[i]
    vmovsd  (%rax), %xmm6         # load w[i]
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)         # store w[i]

    addq    %r12, %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .Lrow4

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
