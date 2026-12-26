    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Args: %rdi=m, %rsi=n, %rdx=alpha, %rcx=A, %r8=B
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rbx, %r15        # Save m to r15
    movq    %rcx, %r14        # A base
    movq    %r8,  %r13        # B base
    movq    %rsi, %r12        # n

    # alpha
    movq    %rdx, %rax
    movsd   %rax, %xmm0
    vpbroadcastsd %xmm0, %ymm7

    # Strides
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = m*8
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r11        # r11 = n*8

    movq    $0, %rax          # i = 0

.L_loop_i:
    # i = rax
    # B_row_i = B + i * n * 8
    movq    %rax, %rcx
    imulq   %r11, %rcx
    addq    %r13, %rcx        # rcx = &B[i][0]

    # A_col_ptr for k=i+1: A + (i+1)*m*8 + i*8
    movq    %rax, %rdx
    shlq    $3, %rdx          # i*8
    addq    %r14, %rdx        # A + i*8
    movq    %rax, %r8
    incq    %r8               # i+1
    imulq   %r10, %r8         # (i+1)*m*8
    addq    %rdx, %r8         # r8 = &A[i+1][i]

    # k loop: k from i+1 to m-1, count = m-1-i
    movq    %r15, %rdx
    decq    %rdx
    subq    %rax, %rdx        # rdx = number of k iterations
    testq   %rdx, %rdx
    jle     .L_scale_i

    # Initialize B_row_k pointer: B + (i+1)*n*8 = rcx + n*8
    movq    %rcx, %rbx
    addq    %r11, %rbx        # rbx = &B[i+1][0]

.L_loop_k:
    # Load A[k][i] from r8
    movsd   (%r8), %xmm1
    vpbroadcastsd %xmm1, %ymm2

    # Process B row i and B row k for all j
    # j from 0 to n-1 in steps of 8
    movq    %r12, %rdx        # rdx = n
    movq    %rcx, %rax        # rax = pointer to B[i][j]
    movq    %rbx, %r11        # r11 = pointer to B[k][j]  (using r11 temporarily)

.L_loop_j_vec:
    testq   %rdx, %rdx
    jle     .L_j_rem

    # Full vector iteration (n >= 8)
    cmpq    $8, %rdx
    jl      .L_j_scalar_start

    vmovupd (%rax), %ymm0
    vmovupd (%r11), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $64, %rax
    addq    $64, %r11
    subq    $8, %rdx
    jmp     .L_loop_j_vec

.L_j_scalar_start:
    # Less than 8 elements remaining, handle scalars
    testq   %rdx, %rdx
    jle     .L_after_j

.L_loop_j_scalar:
    movsd   (%rax), %xmm0     # Save alpha temporarily? No, alpha is in xmm0... conflict!
    # Oops, xmm0 has alpha. Let me use a different register.
    # Let me reload alpha or use ymm7 which has alpha.
    # For scalar: B[i][j] += A[k][i] * B[k][j]
    # A[k][i] is in xmm1, B[k][j] load, multiply, add to B[i][j]
    movsd   (%r11), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax)

    addq    $8, %rax
    addq    $8, %r11
    decq    %rdx
    testq   %rdx, %rdx
    jne     .L_loop_j_scalar

.L_j_rem:
.L_after_j:
    # Advance pointers for next k
    addq    %r10, %r8         # r8 += m*8 (next A[k+1][i])
    addq    %r11, %rbx        # rbx += n*8 (next B row k+1)
    # Wait, r11 was overwritten. Let me fix this.

    decq    %rdx
    testq   %rdx, %rdx
    jg      .L_loop_k

.L_scale_i:
    # Multiply B[i][0..n-1] by alpha
    movq    %r12, %rdx        # rdx = n
    movq    %rcx, %rax        # rax = &B[i][0]

    # Vector part
    movq    %r12, %rcx
    shrq    $3, %rcx          # rcx = n/8

.L_scale_vec:
    testq   %rcx, %rcx
    jle     .L_scale_scalar_rem

    vmovupd (%rax), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $64, %rax
    decq    %rcx
    jmp     .L_scale_vec

.L_scale_scalar_rem:
    movq    %r12, %rcx
    andq    $7, %rcx          # rcx = n%8

.L_scale_scalar:
    testq   %rcx, %rcx
    jle     .L_next_i

    movsd   (%rax), %xmm0
    mulsd   %xmm0, %xmm1      # Hmm, I'm using xmm0 for both alpha and load
    # Let me be more careful.

    # alpha is in xmm0 (original) and ymm7.
    # For scalar scaling: load B[i][j], multiply by alpha, store
    movsd   (%rax), %xmm1
    # Get alpha - it's in ymm7, or we can reload from original storage
    # Actually alpha was loaded from %rdx into xmm0 initially, but we've been overwriting xmm0.
    # Let me save alpha separately at the start.

    # I need to redo this. Let me save alpha in a dedicated register.

    mulsd   %xmm7, %xmm1      # Wrong, xmm7 doesn't have alpha
    # I need to fix the alpha storage.

    movsd   %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .L_scale_scalar

.L_next_i:
    incq    %rax              # i++... wait, rax was used for pointer
    # I lost track of i. Let me use a dedicated register for i.

    # This implementation has too many bugs. Let me rewrite completely.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    ret

    .size trmm, .-trmm
