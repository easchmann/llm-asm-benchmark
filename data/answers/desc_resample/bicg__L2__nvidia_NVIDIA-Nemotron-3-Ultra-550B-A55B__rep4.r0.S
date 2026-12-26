.section .text
.align 16
.globl bicg
.type bicg, @function

bicg:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments (System V AMD64 calling convention)
    # RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p
    # 7th argument (r) is on the stack at 56(%rsp) after the 6 pushes above
    movq    %rcx, %r14            # s base -> r14
    movq    %r8,  %r15            # q base -> r15
    movq    %r9,  %r13            # p base -> r13
    movq    56(%rsp), %r11        # r base -> r11
    movq    %rdi, %r10            # m -> r10
    movq    %rsi, %rcx            # n -> rcx (outer loop counter)
    # rdx already holds A base (current row pointer)
    # Compute row stride = m * 8
    leaq    (,%r10,8), %r12       # stride -> r12

    # Zero the output vector s (length m)
    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector
    movq    %r14, %rdi            # s pointer
    movq    %r10, %rax
    shrq    $2, %rax              # number of 4-element chunks
    testq   %rax, %rax
    jz      zero_scalar
zero_vec_loop:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     zero_vec_loop
zero_scalar:
    movq    %r10, %rax
    andq    $3, %rax              # remainder elements
    testq   %rax, %rax
    jz      zero_done
zero_scalar_loop:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     zero_scalar_loop
zero_done:

    # Main outer loop over rows (n iterations)
outer_loop:
    # Load r_i and broadcast to YMM1
    vmovsd  (%r11), %xmm1
    vbroadcastsd %xmm1, %ymm1
    addq    $8, %r11              # advance r pointer

    # Compute q[i] = dot(row_i, p)
    vxorpd  %ymm2, %ymm2, %ymm2   # vector accumulator
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar accumulator
    movq    %r10, %rax
    shrq    $2, %rax              # vector chunk count
    testq   %rax, %rax
    jz      dot_scalar
    movq    %rdx, %rdi            # row pointer
    movq    %r13, %rsi            # p pointer
dot_vec_loop:
    vmovupd (%rdi), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     dot_vec_loop
dot_scalar:
    movq    %r10, %rax
    andq    $3, %rax              # remainder count
    testq   %rax, %rax
    jz      dot_hsum
dot_scalar_loop:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%rsi), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     dot_scalar_loop
dot_hsum:
    # Horizontal sum of ymm2 (4 doubles)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # Add scalar remainder
    vaddsd  %xmm5, %xmm2, %xmm2
    # Store q[i]
    vmovsd  %xmm2, (%r15)
    addq    $8, %r15

    # Accumulate s += r_i * row_i
    movq    %r14, %rdi            # s pointer
    movq    %rdx, %rsi            # row pointer
    movq    %r10, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      s_scalar
s_vec_loop:
    vmovupd (%rdi), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rax
    jnz     s_vec_loop
s_scalar:
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      s_done
s_scalar_loop:
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rdi), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rax
    jnz     s_scalar_loop
s_done:

    # Advance to next row
    addq    %r12, %rdx
    # Decrement row counter
    decq    %rcx
    jnz     outer_loop

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
