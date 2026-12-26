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

    # Load arguments (System V AMD64 ABI)
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r11          # tsteps counter
    movq    %rsi, %r13          # n
    movq    %rdx, %r8           # src base (A)
    movq    %rcx, %r9           # dst base (B)

    # Precompute constants
    leaq    (%r13,%r13,8), %r10 # row_stride = n * 8 (actually n*8, but n*8 = n*8; lea (r13,r13,8) = 9*r13? Wait: row_stride = n * 8. Correct: leaq (%r13,%r13,8) = r13 + 8*r13 = 9*r13. That's wrong. Should be n*8. Use leaq (,%r13,8) or shl. Let's fix: leaq (,%r13,8), %r10)
    leaq    (,%r13,8), %r10     # row_stride = n * 8
    movq    %r13, %r14
    subq    $2, %r14            # interior_cols = n - 2
    movq    %r14, %rbp
    shrq    $2, %rbp            # vector_count = interior_cols / 4

    # Load constant 0.2 into ymm0 (broadcast to 4 lanes)
    vmovsd  .Lconst_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Check tsteps (though guaranteed >=1)
    testq   %r11, %r11
    jz      .Lend

.Louter_loop:
    movq    $2, %r12            # two half-steps per tstep

.Lhalf_step_loop:
    # Set up row pointers for first interior row (i=1)
    movq    %r8, %rsi           # up = src_base (row 0)
    leaq    (%r8,%r10), %rax    # center = src_base + row_stride (row 1)
    leaq    (%r8,%r10,2), %rbx  # down = src_base + 2*row_stride (row 2)
    leaq    (%r9,%r10), %rcx    # dst = dst_base + row_stride (row 1)
    movq    %r14, %r15          # row_count = interior_cols

.Lrow_loop:
    # Vectorized column loop (process 4 columns per iteration)
    movq    $8, %rdx            # byte offset for column 1 (1*8)
    movq    %rbp, %rdi          # vector loop counter
    testq   %rdi, %rdi
    jz      .Lvector_done

.Lvector_loop:
    vmovupd (%rax,%rdx), %ymm1          # center
    vmovupd -8(%rax,%rdx), %ymm2        # left
    vmovupd 8(%rax,%rdx), %ymm3         # right
    vmovupd (%rsi,%rdx), %ymm4          # up
    vmovupd (%rbx,%rdx), %ymm5          # down

    vaddpd  %ymm2, %ymm1, %ymm1         # center + left
    vaddpd  %ymm3, %ymm1, %ymm1         # + right
    vaddpd  %ymm4, %ymm1, %ymm1         # + up
    vaddpd  %ymm5, %ymm1, %ymm1         # + down
    vmulpd  %ymm0, %ymm1, %ymm1         # * 0.2
    vmovupd %ymm1, (%rcx,%rdx)          # store to dst

    addq    $32, %rdx                   # advance by 4 columns (4*8)
    decq    %rdi
    jnz     .Lvector_loop

.Lvector_done:
    # Remainder columns (1 to 3)
    movq    %r14, %rdi
    andq    $3, %rdi                    # rem = interior_cols % 4
    testq   %rdi, %rdi
    jz      .Lremainder_done

.Lremainder_loop:
    vmovsd  (%rax,%rdx), %xmm1          # center
    vmovsd  -8(%rax,%rdx), %xmm2        # left
    vmovsd  8(%rax,%rdx), %xmm3         # right
    vmovsd  (%rsi,%rdx), %xmm4          # up
    vmovsd  (%rbx,%rdx), %xmm5          # down

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rdx)

    addq    $8, %rdx
    decq    %rdi
    jnz     .Lremainder_loop

.Lremainder_done:
    # Advance to next row
    movq    %rax, %rsi          # up = center
    movq    %rbx, %rax          # center = down
    addq    %r10, %rbx          # down += row_stride
    addq    %r10, %rcx          # dst += row_stride
    decq    %r15
    jnz     .Lrow_loop

    # Swap src and dst for next half-step
    xchgq   %r8, %r9

    decq    %r12
    jnz     .Lhalf_step_loop

    decq    %r11
    jnz     .Louter_loop

.Lend:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.Lconst_0_2:
    .quad 0x3FC999999999999A    # 0.2 in double precision
