# -----------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#   tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
# -----------------------------------------------------------------------------
    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # align stack

    # tsteps = rdi, n = rsi, A = rdx, B = rcx
    movq    %rdi, %r15             # tsteps
    movq    %rsi, %r14             # n
    movq    %rdx, %r13             # A
    movq    %rcx, %r12             # B

    # constants
    movsd   .Lc125(%rip), %xmm15   # 0.125

    # n-2 and loop limits
    leaq    -2(%r14), %rbx         # n-2
    leaq    -1(%r14), %rax         # n-1 (last index for interior)

    # Loop over tsteps
.Ltstep_loop:
    # ---------------------------------------------------------
    # Forward step: B[i][j][k] = A[i][j][k] + 0.125*(...)
    # We'll iterate i from 1 to n-2
    movq    $1, %r8                # i
.Li_forward:
    cmpq    %rbx, %r8
    jg      .Lafter_forward

    movq    $1, %r9                # j
.Lj_forward:
    cmpq    %rbx, %r9
    jg      .Lnext_i_forward

    movq    $1, %r10               # k
.Lk_forward:
    cmpq    %rbx, %r10
    jg      .Lnext_j_forward

    # compute indices:
    # idx(i,j,k) = ((i*n)+j)*n + k
    imulq   %r14, %r8, %rax        # i*n
    addq    %r9, %rax              # i*n + j
    imulq   %r14, %rax, %rax       # (i*n+j)*n
    addq    %r10, %rax             # + k

    # Load A[i][j][k]
    movsd   (%r13,%rax,8), %xmm0   # A0
    movsd   %xmm0, %xmm1           # copy for later

    # A[i+1][j][k]
    movq    %rax, %rdx
    addq    %r14, %rdx
    imulq   %r14, %rdx, %rdx       # (i+1)*n? Wait: index offset wrong.
    # Better to compute by pointer arithmetic:
    # We'll instead use separate pointers for neighbor planes.

    # To avoid recomputing many times, we'll flatten using base addresses
    # Instead: we'll compute base A and B pointers for current i,j,k.
    # So redo:
    leaq    (%r13,%rax,8), %r11    # &A[i][j][k]
    leaq    (%r12,%rax,8), %rcx    # &B[i][j][k]

    # A[i][j][k]
    movsd   (%r11), %xmm0
    movapd  %xmm0, %xmm1           # xmm1 = A[i][j][k]

    # A[i+1][j][k]  : offset + n*n*8
    movsd   n*n*8(%r11), %xmm2     # but n is runtime, can't use direct. Use mul.

    # Actually we need to compute sizes
    # Let's calculate full strides:
    # n2 = n*n
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %rbx_n2          # we'll keep in a reg.
    # We'll keep n2 in %rbx? We already used rbx for n-2, save old.

    # --- Save registers before using many temps ---
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # compute n2
    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r15             # n2

    # offset1 = n2 (for i+1)
    movq    %r15, %rdx
    imulq   $8, %rdx
    movsd   (%r11,%rdx), %xmm2     # A[i+1]

    # A[i-1][j][k]
    subq    %r15, %rax             # -n2
    negq    %rax
    movq    %rax, %rdx
    negq    %rdx
    imulq   $8, %rdx
    movsd   (%r11,%rdx), %xmm3     # A[i-1]

    # A[i][j+1][k] : offset n (1 row)
    movq    %r14, %rdx
    imulq   $8, %rdx
    movsd   (%r11,%rdx), %xmm4     # A[j+1]

    # A[i][j-1][k]
    movq    %r14, %rdx
    negq    %rdx
    imulq   $8, %rdx
    movsd   (%r11,%rdx), %xmm5     # A[j-1]

    # A[i][j][k+1] : offset 1
    movsd   8(%r11), %xmm6         # A[k+1]

    # A[i][j][k-1]
    movsd   -8(%r11), %xmm7        # A[k-1]

    # formula: 0.125*(neighbor - 2*center)
    # center in xmm1
    # Compute neighbor sums:
    # sum = (xmm2 - 2*xmm1 + xmm3) + (xmm4 - 2*xmm1 + xmm5) + (xmm6 - 2*xmm1 + xmm7)

    movapd  %xmm2, %xmm8
    subsd   %xmm1, %xmm8
    subsd   %xmm1, %xmm8           # xmm8 = A[i+1] - 2*center
    addsd   %xmm3, %xmm8           # + A[i-1]

    movapd  %xmm4, %xmm9
    subsd   %xmm1, %xmm9
    subsd   %xmm1, %xmm9
    addsd   %xmm5, %xmm9

    movapd  %xmm6, %xmm10
    subsd   %xmm1, %xmm10
    subsd   %xmm1, %xmm10
    addsd   %xmm7, %xmm10

    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8

    # multiply by 0.125
    mulsd   %xmm15, %xmm8

    # add original center
    addsd   %xmm1, %xmm8
    movsd   %xmm8, (%rcx)          # B[i][j][k] = result

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    incq    %r10
    jmp     .Lk_forward
.Lnext_j_forward:
    incq    %r9
    jmp     .Lj_forward
.Lnext_i_forward:
    incq    %r8
    jmp     .Li_forward
.Lafter_forward:

    # ---------------------------------------------------------
    # Backward step: A[i][j][k] = B[i][j][k] + 0.125*(...)
    # Same loops but swap A and B
    movq    $1, %r8
.Li_backward:
    cmpq    %rbx, %r8
    jg      .Ldone_tstep

    movq    $1, %r9
.Lj_backward:
    cmpq    %rbx, %r9
    jg      .Lnext_i_backward

    movq    $1, %r10
.Lk_backward:
    cmpq    %rbx, %r10
    jg      .Lnext_j_backward

    # compute index = ((i*n)+j)*n + k
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r9, %rax
    imulq   %r14, %rax
    addq    %r10, %rax

    leaq    (%r13,%rax,8), %r11    # &A[i][j][k]
    leaq    (%r12,%rax,8), %rcx    # &B[i][j][k]

    movsd   (%rcx), %xmm0
    movapd  %xmm0, %xmm1

    # compute n2
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %r14, %rax
    imulq   %r14, %rax
    movq    %rax, %r15             # n2

    # B[i+1]
    movq    %r15, %rdx
    imulq   $8, %rdx
    movsd   (%rcx,%rdx), %xmm2
    # B[i-1]
    movq    %r15, %rdx
    negq    %rdx
    imulq   $8, %rdx
    movsd   (%rcx,%rdx), %xmm3

    # B[j+1]
    movq    %r14, %rdx
    imulq   $8, %rdx
    movsd   (%rcx,%rdx), %xmm4
    # B[j-1]
    movq    %r14, %rdx
    negq    %rdx
    imulq   $8, %rdx
    movsd   (%rcx,%rdx), %xmm5

    # B[k+1], B[k-1]
    movsd   8(%rcx), %xmm6
    movsd   -8(%rcx), %xmm7

    movapd  %xmm2, %xmm8
    subsd   %xmm1, %xmm8
    subsd   %xmm1, %xmm8
    addsd   %xmm3, %xmm8

    movapd  %xmm4, %xmm9
    subsd   %xmm1, %xmm9
    subsd   %xmm1, %xmm9
    addsd   %xmm5, %xmm9

    movapd  %xmm6, %xmm10
    subsd   %xmm1, %xmm10
    subsd   %xmm1, %xmm10
    addsd   %xmm7, %xmm10

    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8
    mulsd   %xmm15, %xmm8
    addsd   %xmm1, %xmm8
    movsd   %xmm8, (%r11)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8

    incq    %r10
    jmp     .Lk_backward
.Lnext_j_backward:
    incq    %r9
    jmp     .Lj_backward
.Lnext_i_backward:
    incq    %r8
    jmp     .Li_backward
.Ldone_tstep:

    decq    %r15
    jnz     .Ltstep_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc125:
    .double 0.125
    .size   heat3d, .-heat3d
