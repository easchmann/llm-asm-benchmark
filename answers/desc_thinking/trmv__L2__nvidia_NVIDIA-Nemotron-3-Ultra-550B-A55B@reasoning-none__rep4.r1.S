.text
.global trmv
.type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# L: lower-triangular matrix (row-major), y = L * x
# Registers on entry (System V AMD64 ABI):
#   %rdi = n
#   %rsi = L
#   %rdx = x
#   %rcx = y

trmv:
    # Save callee-saved registers we use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # %r12 = n
    movq    %rsi, %r13        # %r13 = L
    movq    %rdx, %r14        # %r14 = x
    movq    %rcx, %r15        # %r15 = y

    testq   %r12, %r12
    jle     .L_done

    # i = 0
    xorq    %rax, %rax

.L_outer:
    # Row i base address
    imulq   %r12, %rax, %rbx  # %rbx = i * n
    addq    %r13, %rbx        # %rbx = &L[i*n]

    # We will sum up to j = i-1 in vector loop
    leaq    -1(%rax), %rdx    # %rdx = i-1
    testq   %rdx, %rdx
    js      .L_scalar_diag    # if i == 0, skip vector loop

    # Vectorized dot product for j = 0 .. i-1, step 4
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq    %rcx, %rcx            # j = 0

.L_vec_loop:
    # Check if j+3 <= i-1  <=> j <= i-4
    leaq    3(%rcx), %rsi
    cmpq    %rdx, %rsi
    jg      .L_vec_done

    vmovupd (%r14,%rcx,8), %ymm1          # load x[j..j+3]
    vmovupd (%rbx,%rcx,8), %ymm2          # load L[i,j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1           # x * L
    vaddpd  %ymm1, %ymm0, %ymm0           # acc += x * L
    addq    $4, %rcx
    jmp     .L_vec_loop

.L_vec_done:
    # Horizontal sum of %ymm0 (4 doubles) -> scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Remaining scalar loop for j = rcx .. i-1
    cmpq    %rdx, %rcx
    jg      .L_scalar_diag

.L_scalar_tail:
    vmovsd  (%r14,%rcx,8), %xmm1          # x[j]
    vmovsd  (%rbx,%rcx,8), %xmm2          # L[i,j]
    vmulsd  %xmm2, %xmm1, %xmm1           # x[j] * L[i,j]
    vaddsd  %xmm1, %xmm0, %xmm0           # accumulate
    addq    $1, %rcx
    cmpq    %rdx, %rcx
    jle     .L_scalar_tail

.L_scalar_diag:
    # Add diagonal element L[i,i] * x[i]
    vmovsd  (%r14,%rax,8), %xmm1          # x[i]
    vmovsd  (%rbx,%rax,8), %xmm2          # L[i,i]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result y[i]
    vmovsd  %xmm0, (%r15,%rax,8)

    # Next i
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .L_outer

.L_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.size trmv, .-trmv
