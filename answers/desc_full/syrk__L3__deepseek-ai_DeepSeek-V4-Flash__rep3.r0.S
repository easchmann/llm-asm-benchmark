    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # align stack

    # Move parameters to registers we can use
    movq    %rdi, %r12            # n
    movq    %rsi, %r13            # m
    movq    %rdx, %r14            # C
    movq    %rcx, %r15            # A
    movsd   %xmm0, %xmm8          # alpha
    movsd   %xmm1, %xmm9          # beta

    # For double-precision operations, broadcast alphas and betas
    vbroadcastsd %xmm8, %ymm14    # ymm14 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm9, %ymm15    # ymm15 = [beta, beta, beta, beta]

    # Loop over i (rows of C) from 0 to n-1
    xorq    %r10, %r10            # i = 0
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Lend

    # Compute offset of row i in C: i * n
    movq    %r10, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8 # r8 = &C[i][0]

    # Loop over j (columns) from 0 to i (lower triangle)
    xorq    %r11, %r11            # j = 0
.Lcol_loop:
    cmpq    %r10, %r11
    jg      .Lnext_row

    # Compute address of C[i][j]
    movq    %r11, %rax
    imulq   %r12, %rax
    leaq    (%r8, %r11, 8), %rbx  # rbx = &C[i][j]
    # Actually we need the address offset = i*n + j
    leaq    (%r8, %r11, 8), %rbx  # already correct because r8 = C + i*n

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # address of A[i][0] = A + i*m
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r9  # r9 = &A[i][0]
    # address of A[j][0] = A + j*m
    movq    %r11, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rcx # rcx = &A[j][0]

    # Initialize accumulator to 0
    vxorpd  %ymm13, %ymm13, %ymm13   # sum = 0
    xorq    %rdx, %rdx               # k = 0

    # Vectorized dot product with 4-element chunks
.Ldot_loop:
    cmpq    %r13, %rdx
    jge     .Ldot_done
    leaq    4(%rdx), %rax
    cmpq    %r13, %rax
    jle     .Lvector_chunk

    # Scalar remainder
.Lscalar_loop:
    cmpq    %r13, %rdx
    jge     .Ldot_done
    movsd   (%r9, %rdx, 8), %xmm10
    movsd   (%rcx, %rdx, 8), %xmm11
    mulsd   %xmm11, %xmm10
    vaddsd  %xmm10, %xmm13, %xmm13
    incq    %rdx
    jmp     .Lscalar_loop

.Lvector_chunk:
    vmovupd (%r9, %rdx, 8), %ymm10       # load 4 from A[i]
    vmovupd (%rcx, %rdx, 8), %ymm11      # load 4 from A[j]
    vmulpd  %ymm11, %ymm10, %ymm10       # multiply
    vaddpd  %ymm10, %ymm13, %ymm13       # accumulate
    addq    $4, %rdx
    jmp     .Ldot_loop

.Ldot_done:
    # Horizontal sum of ymm13 (4 doubles)
    vhaddpd %ymm13, %ymm13, %ymm13
    vhaddpd %ymm13, %ymm13, %ymm13
    vmovsd  %xmm13, %xmm12               # xmm12 = sum
    # Actually use vextractf128 to get upper half
    vextractf128 $1, %ymm13, %xmm10
    vaddsd  %xmm10, %xmm12, %xmm12       # sum = lower + upper

    # Now compute C[i][j] = alpha * sum + beta * C[i][j]
    mulsd   %xmm8, %xmm12                # alpha * sum
    movsd   (%rbx), %xmm10               # C[i][j]
    mulsd   %xmm9, %xmm10                # beta * C[i][j]
    addsd   %xmm10, %xmm12
    movsd   %xmm12, (%rbx)               # store back

    incq    %r11
    jmp     .Lcol_loop

.Lnext_row:
    incq    %r10
    jmp     .Lrow_loop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret
    .size syrk, .-syrk
