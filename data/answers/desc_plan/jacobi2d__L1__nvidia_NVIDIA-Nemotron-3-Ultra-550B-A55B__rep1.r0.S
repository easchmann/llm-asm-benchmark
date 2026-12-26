.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %rbx          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

    # Precompute stride = 8*n
    leaq    0(,%r12,8), %r15    # r15 = 8*n

    # rbp = n-1 (row loop bound)
    movq    %r12, %rbp
    decq    %rbp

    # Load constant 0.2 into YMM0 (broadcast to 4 doubles)
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.outer_loop:
    testq   %rbx, %rbx
    je      .done

    # ---------- Phase 1: src = A (r13), dst = B (r14) ----------
    movq    %r13, %r8
    movq    %r14, %r9

    # Phase 1 row-pointer setup
    movq    $1, %rcx                    # i = 1
    leaq    (%r8,%r15), %r10            # src_row_i   = src + stride
    movq    %r8, %r11                   # src_row_im1 = src
    leaq    (%r8,%r15,2), %rdx          # src_row_ip1 = src + 2*stride
    leaq    (%r9,%r15), %rsi            # dst_row_i   = dst + stride
    leaq    -2(%r12), %rdi              # rdi = n-2
    salq    $3, %rdi                    # max_col_offset = (n-2)*8

.Lp1_i_loop:
    cmpq    %rbp, %rcx
    jge     .Lp1_i_loop_end

    # Vectorized column loop (4 doubles per iteration)
    leaq    -24(%rdi), %r8              # vector_limit = max_col_offset - 24
    movq    $8, %rax                    # col_off = 8 (j=1)

.Lp1_vector_loop:
    cmpq    %r8, %rax
    jg      .Lp1_vector_loop_end

    vmovupd (%r10,%rax), %ymm1          # center
    vmovupd -8(%r10,%rax), %ymm2        # left
    vmovupd 8(%r10,%rax), %ymm3         # right
    vmovupd (%r11,%rax), %ymm4          # up
    vmovupd (%rdx,%rax), %ymm5          # down

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rsi,%rax)

    addq    $32, %rax
    jmp     .Lp1_vector_loop

.Lp1_vector_loop_end:

    # Scalar remainder loop (1-3 columns)
.Lp1_scalar_loop:
    cmpq    %rdi, %rax
    jg      .Lp1_scalar_loop_end

    vmovsd  (%r10,%rax), %xmm1          # center
    vmovsd  -8(%r10,%rax), %xmm2        # left
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%r10,%rax), %xmm2         # right
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r11,%rax), %xmm2          # up
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdx,%rax), %xmm2          # down
    vaddsd  %xmm2, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1         # multiply by 0.2

    vmovsd  %xmm1, (%rsi,%rax)

    addq    $8, %rax
    jmp     .Lp1_scalar_loop

.Lp1_scalar_loop_end:

    # Advance row pointers for next i
    addq    %r15, %r10
    addq    %r15, %r11
    addq    %r15, %rdx
    addq    %r15, %rsi
    incq    %rcx
    jmp     .Lp1_i_loop

.Lp1_i_loop_end:

    # ---------- Phase 2: src = B (r14), dst = A (r13) ----------
    movq    %r14, %r8
    movq    %r13, %r9

    # Phase 2 row-pointer setup
    movq    $1, %rcx
    leaq    (%r8,%r15), %r10
    movq    %r8, %r11
    leaq    (%r8,%r15,2), %rdx
    leaq    (%r9,%r15), %rsi
    leaq    -2(%r12), %rdi
    salq    $3, %rdi

.Lp2_i_loop:
    cmpq    %rbp, %rcx
    jge     .Lp2_i_loop_end

    leaq    -24(%rdi), %r8
    movq    $8, %rax

.Lp2_vector_loop:
    cmpq    %r8, %rax
    jg      .Lp2_vector_loop_end

    vmovupd (%r10,%rax), %ymm1
    vmovupd -8(%r10,%rax), %ymm2
    vmovupd 8(%r10,%rax), %ymm3
    vmovupd (%r11,%rax), %ymm4
    vmovupd (%rdx,%rax), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rsi,%rax)

    addq    $32, %rax
    jmp     .Lp2_vector_loop

.Lp2_vector_loop_end:

.Lp2_scalar_loop:
    cmpq    %rdi, %rax
    jg      .Lp2_scalar_loop_end

    vmovsd  (%r10,%rax), %xmm1
    vmovsd  -8(%r10,%rax), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  8(%r10,%rax), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%r11,%rax), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdx,%rax), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rsi,%rax)

    addq    $8, %rax
    jmp     .Lp2_scalar_loop

.Lp2_scalar_loop_end:

    addq    %r15, %r10
    addq    %r15, %r11
    addq    %r15, %rdx
    addq    %r15, %rsi
    incq    %rcx
    jmp     .Lp2_i_loop

.Lp2_i_loop_end:

    # End of one time step
    decq    %rbx
    jne     .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
