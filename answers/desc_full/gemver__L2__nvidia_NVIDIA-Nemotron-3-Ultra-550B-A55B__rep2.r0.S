.text
.global gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx

    # Save alpha and beta in XMM14, XMM15
    vmovapd %xmm0, %xmm14        # alpha
    vmovapd %xmm1, %xmm15        # beta

    # Stack layout after two pushes (rsp = original_rsp - 16):
    # [rsp]       = saved rbx
    # [rsp+8]     = saved rbp
    # [rsp+16]    = return address
    # [rsp+24]    = w
    # [rsp+32]    = x
    # [rsp+40]    = y
    # [rsp+48]    = z

    # Register assignment for arguments (System V AMD64):
    # %rdi = n
    # %rsi = A
    # %rdx = u1
    # %rcx = v1
    # %r8  = u2
    # %r9  = v2

    ################################################################
    # Step 1: A += u1 * v1^T + u2 * v2^T
    ################################################################
    # Use %rbp for row index i, %rbx for current row pointer, %rax for column index j
    # %r11 = n*8 (byte stride for row increment)
    leaq    (%rdi,%rdi,8), %r11       # %r11 = n*8? Wait: n*8 = n<<3. Better: leaq (%rdi,,%rdi,8) no.
    # Correct: n*8 = n << 3. Use shift.
    movq    %rdi, %r11
    salq    $3, %r11                  # %r11 = n * 8

    movq    %rsi, %rbx                # row_base = A (i=0)
    xorq    %rbp, %rbp                # i = 0

.L_step1_outer:
    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%rdx,%rbp,8), %xmm0      # u1[i]
    vmovsd  (%r8,%rbp,8), %xmm1       # u2[i]
    vbroadcastsd %xmm0, %ymm0         # ymm0 = u1[i] * 4
    vbroadcastsd %xmm1, %ymm1         # ymm1 = u2[i] * 4

    xorq    %rax, %rax                # j = 0

.L_step1_inner_vec:
    # Vectorized loop: process 4 doubles per iteration
    vmovupd (%rcx,%rax,8), %ymm2      # v1[j:j+3]
    vmovupd (%r9,%rax,8), %ymm3       # v2[j:j+3]
    vmulpd  %ymm0, %ymm2, %ymm2       # u1[i] * v1
    vmulpd  %ymm1, %ymm3, %ymm3       # u2[i] * v2
    vaddpd  %ymm3, %ymm2, %ymm2       # u1*v1 + u2*v2
    vmovupd (%rbx,%rax,8), %ymm3      # A[i,j:j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)      # store back
    addq    $4, %rax
    cmpq    %rdi, %rax
    jb      .L_step1_inner_vec

    # Remainder loop for n % 4 != 0
    movq    %rax, %r10                # remainder start index
.L_step1_inner_rem:
    cmpq    %rdi, %r10
    jae     .L_step1_inner_rem_done
    vmovsd  (%rcx,%r10,8), %xmm2      # v1[j]
    vmovsd  (%r9,%r10,8), %xmm3       # v2[j]
    vmulsd  %xmm0, %xmm2, %xmm2       # u1[i] * v1[j]
    vmulsd  %xmm1, %xmm3, %xmm3       # u2[i] * v2[j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r10,8)
    incq    %r10
    jmp     .L_step1_inner_rem
.L_step1_inner_rem_done:

    # Next row
    addq    %r11, %rbx                # row_base += n*8
    incq    %rbp
    cmpq    %rdi, %rbp
    jb      .L_step1_outer

    ################################################################
    # Step 2: x = x + beta * A^T * y + z
    ################################################################
    # Load x, y, z from stack
    movq    32(%rsp), %rbp            # %rbp = x
    movq    40(%rsp), %rax            # %rax = y
    movq    48(%rsp), %rbx            # %rbx = z

    # First: x = x + z
    xorq    %rdx, %rdx                # i = 0
.L_step2_xz_vec:
    vmovupd (%rbp,%rdx,8), %ymm0
    vmovupd (%rbx,%rdx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rdx,8)
    addq    $4, %rdx
    cmpq    %rdi, %rdx
    jb      .L_step2_xz_vec

.L_step2_xz_rem:
    cmpq    %rdi, %rdx
    jae     .L_step2_xz_rem_done
    vmovsd  (%rbp,%rdx,8), %xmm0
    vaddsd  (%rbx,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rdx,8)
    incq    %rdx
    jmp     .L_step2_xz_rem
.L_step2_xz_rem_done:

    # Now compute x += beta * A^T * y
    # Use %rcx for row index j, %r8 for row_base, %rdx for column index i
    xorq    %rcx, %rcx                # j = 0
    movq    %rsi, %r8                 # row_base = A (j=0)

.L_step2_outer:
    # Load y[j], broadcast, multiply by beta
    vmovsd  (%rax,%rcx,8), %xmm0      # y[j]
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0      # ymm0 = beta * y[j] (broadcasted)

    xorq    %rdx, %rdx                # i = 0
.L_step2_inner_vec:
    vmovupd (%r8,%rdx,8), %ymm1       # A[j,i:i+3]
    vmovupd (%rbp,%rdx,8), %ymm2      # x[i:i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2   # x += (beta*y[j]) * A[j,i]
    vmovupd %ymm2, (%rbp,%rdx,8)
    addq    $4, %rdx
    cmpq    %rdi, %rdx
    jb      .L_step2_inner_vec

.L_step2_inner_rem:
    cmpq    %rdi, %rdx
    jae     .L_step2_inner_rem_done
    vmovsd  (%r8,%rdx,8), %xmm1       # A[j,i]
    vmovsd  (%rbp,%rdx,8), %xmm2      # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1       # (beta*y[j]) * A[j,i]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbp,%rdx,8)
    incq    %rdx
    jmp     .L_step2_inner_rem
.L_step2_inner_rem_done:

    # Next row of A
    addq    %r11, %r8                 # row_base += n*8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .L_step2_outer

    ################################################################
    # Step 3: w = w + alpha * A * x
    ################################################################
    # Load w from stack
    movq    24(%rsp), %rbx            # %rbx = w
    # %rsi = A, %rbp = x, %rdi = n, %r11 = n*8, %xmm14 = alpha

    xorq    %rcx, %rcx                # i = 0
    movq    %rsi, %r8                 # row_base = A

.L_step3_outer:
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator = 0
    xorq    %rdx, %rdx                # j = 0

.L_step3_inner_vec:
    vmovupd (%r8,%rdx,8), %ymm1       # A[i,j:j+3]
    vmovupd (%rbp,%rdx,8), %ymm2      # x[j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # acc += A * x
    addq    $4, %rdx
    cmpq    %rdi, %rdx
    jb      .L_step3_inner_vec

    # Horizontal sum of ymm0 (4 doubles) -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits (d2,d3)
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0[0] = d0+d1+d2+d3

    # Remainder loop for n % 4 != 0
.L_step3_inner_rem:
    cmpq    %rdi, %rdx
    jae     .L_step3_inner_rem_done
    vmovsd  (%r8,%rdx,8), %xmm1
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .L_step3_inner_rem
.L_step3_inner_rem_done:

    # Multiply by alpha and add to w[i]
    vmulsd  %xmm14, %xmm0, %xmm0      # alpha * dot
    vaddsd  (%rbx,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rcx,8)

    # Next row
    addq    %r11, %r8                 # row_base += n*8
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .L_step3_outer

    ################################################################
    # Epilogue
    ################################################################
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
