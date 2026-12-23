.global gemver
.type gemver, @function
.align 16
gemver:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments into preserved registers
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    movq    %rdi, %rbx            # n
    movq    %rsi, %r12            # A
    movq    %rdx, %r13            # u1
    movq    %rcx, %r14            # v1
    movq    %r8,  %r15            # u2
    movq    %r9,  %rsi            # v2 (reuse rsi, A saved in r12)

    # Save alpha, beta in XMM registers (XMM2, XMM3)
    vmovsd  %xmm0, %xmm2          # alpha
    vmovsd  %xmm1, %xmm3          # beta

    # Precompute stride = n * 8 (bytes per row)
    leaq    (%rbx,%rbx,8), %r10   # r10 = n*9
    shlq    $3, %r10              # stride = n * 8? Wait: n*9<<3 = n*72. Wrong.
    # Correct: stride = n * 8. So just shift n left by 3.
    movq    %rbx, %r10
    shlq    $3, %r10              # r10 = n * 8

    # ------------------------------------------------------------------
    # Step 1: A = A + u1 * v1^T + u2 * v2^T
    # ------------------------------------------------------------------
    movq    %r12, %r11            # rowA = A
    xorq    %rcx, %rcx            # i = 0
.outer_loop1:
    # Load u1[i], u2[i] and broadcast to YMM
    vmovsd  (%r13,%rcx,8), %xmm4
    vmovsd  (%r15,%rcx,8), %xmm5
    vbroadcastsd %xmm4, %ymm4
    vbroadcastsd %xmm5, %ymm5

    # Vectorized inner loop over j (step 4)
    xorq    %rdx, %rdx            # j = 0
    movq    %rbx, %rax
    subq    $4, %rax
    jl      .inner_scalar1
.align 16
.inner_vector1:
    vmovupd (%r14,%rdx,8), %ymm0      # v1[j:j+4]
    vmovupd (%rsi,%rdx,8), %ymm1      # v2[j:j+4]
    vmulpd  %ymm4, %ymm0, %ymm0       # u1[i] * v1
    vmulpd  %ymm5, %ymm1, %ymm1       # u2[i] * v2
    vaddpd  %ymm1, %ymm0, %ymm0       # u1*v1 + u2*v2
    vaddpd  (%r11,%rdx,8), %ymm0, %ymm1
    vmovupd %ymm1, (%r11,%rdx,8)      # store back to A
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jle     .inner_vector1

.inner_scalar1:
    cmpq    %rbx, %rdx
    jge     .inner_done1
    movsd   (%r14,%rdx,8), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   (%rsi,%rdx,8), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    addsd   (%r11,%rdx,8), %xmm0
    movsd   %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .inner_scalar1
.inner_done1:

    # Next row
    addq    %r10, %r11
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .outer_loop1

    # ------------------------------------------------------------------
    # Step 2: x = x + beta * A^T * y + z
    # ------------------------------------------------------------------
    # Load x and z from stack
    movq    24(%rbp), %rdi        # x
    movq    40(%rbp), %rsi        # z
    # First: x += z (vectorized)
    xorq    %rax, %rax
    movq    %rbx, %rcx
    subq    $4, %rcx
    jl      .xz_scalar
.align 16
.xz_vector:
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .xz_vector
.xz_scalar:
    cmpq    %rbx, %rax
    jge     .xz_done
    movsd   (%rdi,%rax,8), %xmm0
    addsd   (%rsi,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    incq    %rax
    jmp     .xz_scalar
.xz_done:

    # Now: x += beta * A^T * y
    movq    32(%rbp), %rsi        # y
    movq    %r12, %r11            # rowA = A (first row)
    xorq    %rcx, %rcx            # j = 0
.align 16
.outer_loop2:
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0   # beta * y[j]
    vbroadcastsd %xmm0, %ymm0     # factor

    xorq    %rax, %rax
    movq    %rbx, %rdx
    subq    $4, %rdx
    jl      .inner_scalar2
.align 16
.inner_vector2:
    vmovupd (%r11,%rax,8), %ymm1   # A[j*n + i] (since row-major, row j)
    vmovupd (%rdi,%rax,8), %ymm2   # x[i]
    vmulpd  %ymm0, %ymm1, %ymm1    # factor * A
    vaddpd  %ymm1, %ymm2, %ymm2    # x += factor * A
    vmovupd %ymm2, (%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jle     .inner_vector2
.inner_scalar2:
    cmpq    %rbx, %rax
    jge     .inner_done2
    movsd   (%r11,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rdi,%rax,8), %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    incq    %rax
    jmp     .inner_scalar2
.inner_done2:

    addq    %r10, %r11            # next row of A
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .outer_loop2

    # ------------------------------------------------------------------
    # Step 3: w = w + alpha * A * x
    # ------------------------------------------------------------------
    movq    16(%rbp), %rsi        # w
    movq    %r12, %r11            # rowA = A
    xorq    %rcx, %rcx            # i = 0
.align 16
.outer_loop3:
    vxorpd  %ymm4, %ymm4, %ymm4   # vector accumulator
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar accumulator

    xorq    %rdx, %rdx            # j = 0
    movq    %rbx, %rax
    subq    $4, %rax
    jl      .inner_scalar3
.align 16
.inner_vector3:
    vmovupd (%r11,%rdx,8), %ymm0   # A[i*n + j]
    vmovupd (%rdi,%rdx,8), %ymm1   # x[j]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %rdx
    cmpq    %rax, %rdx
    jle     .inner_vector3
.inner_scalar3:
    cmpq    %rbx, %rdx
    jge     .inner_done3
    movsd   (%r11,%rdx,8), %xmm0
    mulsd   (%rdi,%rdx,8), %xmm0
    addsd   %xmm0, %xmm5
    incq    %rdx
    jmp     .inner_scalar3
.inner_done3:

    # Horizontal sum of ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    # Add scalar part
    addsd   %xmm5, %xmm4
    # Multiply by alpha
    vmulsd  %xmm2, %xmm4, %xmm4
    # Add to w[i]
    addsd   (%rsi,%rcx,8), %xmm4
    movsd   %xmm4, (%rsi,%rcx,8)

    # Next row
    addq    %r10, %r11
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .outer_loop3

    # Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
