.section .rodata
.align 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125   # 0.125 for ymm0
.LC1:
    .double 0.25, 0.25, 0.25, 0.25       # 0.25 for ymm1

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $16, %rsp          # keep stack 16-byte aligned, space for locals if needed

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r14         # tsteps
    movq    %rsi, %r13         # n
    movq    %rdx, %r12         # A (src_base for first half-step)
    movq    %rcx, %rbx         # B (dst_base for first half-step)

    # Compute n_sq = n * n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %r15         # n_sq

    # Load constants into YMM registers
    vmovupd .LC0(%rip), %ymm0  # 0.125
    vmovupd .LC1(%rip), %ymm1  # 0.25

    # Check tsteps
    testq   %r14, %r14
    jz      .Lend

.Ltstep_loop:
    ################################################################
    # First half-step: dst = B (rbx), src = A (r12)
    ################################################################
    # Compute n8 = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r10         # r10 = n8 (stride for j)

    # Initialize base pointers for i=1
    # Need n_sq8 = n_sq * 8 for initialization
    movq    %r15, %rdx
    shlq    $3, %rdx           # rdx = n_sq8
    movq    %r12, %r8          # r8 = src_i_minus_1 (plane i-1 = 0)
    movq    %r12, %r9
    addq    %rdx, %r9          # r9 = src_i (plane i=1)
    movq    %r12, %rax
    addq    %rdx, %rax
    addq    %rdx, %rax         # rax = src_i_plus_1 (plane i=2)
    movq    %rbx, %rbp
    addq    %rdx, %rbp         # rbp = dst_i (plane i=1)

    # i loop (i from 1 to n-2)
    movq    $1, %rdi           # i = 1
    movq    %r13, %rcx
    subq    $2, %rcx           # rcx = n-2 (i loop limit)
1:  # .Li_loop1
        # j loop initialization
        movq    $1, %rsi           # j = 1
        movq    %r10, %r11         # r11 = j_offset = n8 (for j=1)
        # j loop limit (n-2) will be recomputed at loop end
    2:  # .Lj_loop1
            # Add j_offset to base pointers to get current j pointers
            addq    %r11, %r8
            addq    %r11, %r9
            addq    %r11, %rax
            addq    %r11, %rbp

            # Save rsi (j) and rdi (i) because we use them as temporaries in k-loop
            pushq   %rsi
            pushq   %rdi

            # Compute vector loop limit offset: (n-5)*8
            movq    %r13, %rcx
            subq    $5, %rcx
            shlq    $3, %rcx           # rcx = (n-5)*8
            # Compute scalar loop limit offset: (n-2)*8
            movq    %r13, %rdx
            subq    $2, %rdx
            shlq    $3, %rdx           # rdx = (n-2)*8
            pushq   %rdx               # save scalar_limit_offset on stack

            # Initialize k_offset = 8 (k=1)
            movq    $8, %rdx
            cmpq    $8, %rcx
            jl      3f                 # skip vector loop if n-5 < 1

    4:  # .Lvector_loop1
            # Load 4 doubles (256-bit) for each needed neighbor
            # Center: src[i][j][k]
            vmovupd (%r9,%rdx), %ymm2
            # k-1 neighbor
            vmovupd -8(%r9,%rdx), %ymm3
            # k+1 neighbor
            vmovupd 8(%r9,%rdx), %ymm4
            # i-1 neighbor
            vmovupd (%r8,%rdx), %ymm5
            # i+1 neighbor
            vmovupd (%rax,%rdx), %ymm6
            # j-1 neighbor: base = r9 - n8
            movq    %r9, %rsi
            subq    %r10, %rsi         # rsi = r9 - r10
            vmovupd (%rsi,%rdx), %ymm7
            # j+1 neighbor: base = r9 + n8
            leaq    (%r9,%r10), %rdi   # rdi = r9 + r10
            vmovupd (%rdi,%rdx), %ymm8

            # Compute: sum = i-1 + i+1 + j-1 + j+1 + k-1 + k+1
            vaddpd  %ymm5, %ymm6, %ymm9
            vaddpd  %ymm7, %ymm8, %ymm10
            vaddpd  %ymm3, %ymm4, %ymm11
            vaddpd  %ymm9, %ymm10, %ymm9
            vaddpd  %ymm9, %ymm11, %ymm9
            # 0.125 * sum
            vmulpd  %ymm0, %ymm9, %ymm9
            # 0.25 * center
            vmulpd  %ymm1, %ymm2, %ymm2
            # result
            vaddpd  %ymm9, %ymm2, %ymm2
            # Store to dst
            vmovupd %ymm2, (%rbp,%rdx)

            addq    $32, %rdx            # k_offset += 32 (4 doubles)
            cmpq    %rdx, %rcx
            jge     4b

    3:  # .Lscalar_loop1
            popq    %rcx                 # rcx = scalar_limit_offset
    5:  # .Lscalar_loop1
            cmpq    %rdx, %rcx
            jl      6f                   # if k_offset > scalar_limit_offset, done

            # Scalar loads (using xmm registers)
            vmovsd  (%r9,%rdx), %xmm2
            vmovsd  -8(%r9,%rdx), %xmm3
            vmovsd  8(%r9,%rdx), %xmm4
            vmovsd  (%r8,%rdx), %xmm5
            vmovsd  (%rax,%rdx), %xmm6
            movq    %r9, %rsi
            subq    %r10, %rsi
            vmovsd  (%rsi,%rdx), %xmm7
            leaq    (%r9,%r10), %rdi
            vmovsd  (%rdi,%rdx), %xmm8

            # Scalar computation
            vaddsd  %xmm3, %xmm4, %xmm9
            vaddsd  %xmm5, %xmm6, %xmm10
            vaddsd  %xmm7, %xmm8, %xmm11
            vaddsd  %xmm9, %xmm10, %xmm9
            vaddsd  %xmm9, %xmm11, %xmm9
            vmulsd  %xmm0, %xmm9, %xmm9   # xmm0 holds 0.125 in low 64 bits
            vmulsd  %xmm1, %xmm2, %xmm2   # xmm1 holds 0.25 in low 64 bits
            vaddsd  %xmm9, %xmm2, %xmm2
            vmovsd  %xmm2, (%rbp,%rdx)

            addq    $8, %rdx
            jmp     5b

    6:  # .Lk_done1
            popq    %rdi
            popq    %rsi

            # Restore base pointers (subtract j_offset)
            subq    %r11, %r8
            subq    %r11, %r9
            subq    %r11, %rax
            subq    %r11, %rbp

            # Next j
            addq    %r10, %r11           # j_offset += n8
            incq    %rsi
            # Recompute j loop limit (n-2)
            movq    %r13, %rcx
            subq    $2, %rcx
            cmpq    %rsi, %rcx
            jge     2b

        # End of j loop, update base pointers for next i
        # Compute n_sq8 again
        movq    %r15, %rdx
        shlq    $3, %rdx
        addq    %rdx, %r8
        addq    %rdx, %r9
        addq    %rdx, %rax
        addq    %rdx, %rbp

        incq    %rdi
        # Recompute i loop limit (n-2)
        movq    %r13, %rcx
        subq    $2, %rcx
        cmpq    %rdi, %rcx
        jge     1b

    ################################################################
    # Swap src and dst for second half-step
    ################################################################
    xchgq   %r12, %rbx

    ################################################################
    # Second half-step: dst = A (rbx), src = B (r12)
    ################################################################
    # Compute n8 = n * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r10         # r10 = n8

    # Initialize base pointers for i=1
    movq    %r15, %rdx
    shlq    $3, %rdx           # rdx = n_sq8
    movq    %r12, %r8
    movq    %r12, %r9
    addq    %rdx, %r9
    movq    %r12, %rax
    addq    %rdx, %rax
    addq    %rdx, %rax
    movq    %rbx, %rbp
    addq    %rdx, %rbp

    movq    $1, %rdi
    movq    %r13, %rcx
    subq    $2, %rcx
11: # .Li_loop2
        movq    $1, %rsi
        movq    %r10, %r11
    12: # .Lj_loop2
            addq    %r11, %r8
            addq    %r11, %r9
            addq    %r11, %rax
            addq    %r11, %rbp

            pushq   %rsi
            pushq   %rdi

            movq    %r13, %rcx
            subq    $5, %rcx
            shlq    $3, %rcx
            movq    %r13, %rdx
            subq    $2, %rdx
            shlq    $3, %rdx
            pushq   %rdx

            movq    $8, %rdx
            cmpq    $8, %rcx
            jl      13f

    14: # .Lvector_loop2
            vmovupd (%r9,%rdx), %ymm2
            vmovupd -8(%r9,%rdx), %ymm3
            vmovupd 8(%r9,%rdx), %ymm4
            vmovupd (%r8,%rdx), %ymm5
            vmovupd (%rax,%rdx), %ymm6
            movq    %r9, %rsi
            subq    %r10, %rsi         # rsi = r9 - r10
            vmovupd (%rsi,%rdx), %ymm7
            leaq    (%r9,%r10), %rdi   # rdi = r9 + r10
            vmovupd (%rdi,%rdx), %ymm8

            vaddpd  %ymm5, %ymm6, %ymm9
            vaddpd  %ymm7, %ymm8, %ymm10
            vaddpd  %ymm3, %ymm4, %ymm11
            vaddpd  %ymm9, %ymm10, %ymm9
            vaddpd  %ymm9, %ymm11, %ymm9
            vmulpd  %ymm0, %ymm9, %ymm9
            vmulpd  %ymm1, %ymm2, %ymm2
            vaddpd  %ymm9, %ymm2, %ymm2
            vmovupd %ymm2, (%rbp,%rdx)

            addq    $32, %rdx
            cmpq    %rdx, %rcx
            jge     14b

    13: # .Lscalar_loop2
            popq    %rcx
    15: # .Lscalar_loop2
            cmpq    %rdx, %rcx
            jl      16f

            vmovsd  (%r9,%rdx), %xmm2
            vmovsd  -8(%r9,%rdx), %xmm3
            vmovsd  8(%r9,%rdx), %xmm4
            vmovsd  (%r8,%rdx), %xmm5
            vmovsd  (%rax,%rdx), %xmm6
            movq    %r9, %rsi
            subq    %r10, %rsi
            vmovsd  (%rsi,%rdx), %xmm7
            leaq    (%r9,%r10), %rdi
            vmovsd  (%rdi,%rdx), %xmm8

            vaddsd  %xmm3, %xmm4, %xmm9
            vaddsd  %xmm5, %xmm6, %xmm10
            vaddsd  %xmm7, %xmm8, %xmm11
            vaddsd  %xmm9, %xmm10, %xmm9
            vaddsd  %xmm9, %xmm11, %xmm9
            vmulsd  %xmm0, %xmm9, %xmm9
            vmulsd  %xmm1, %xmm2, %xmm2
            vaddsd  %xmm9, %xmm2, %xmm2
            vmovsd  %xmm2, (%rbp,%rdx)

            addq    $8, %rdx
            jmp     15b

    16: # .Lk_done2
            popq    %rdi
            popq    %rsi

            subq    %r11, %r8
            subq    %r11, %r9
            subq    %r11, %rax
            subq    %r11, %rbp

            addq    %r10, %r11
            incq    %rsi
            movq    %r13, %rcx
            subq    $2, %rcx
            cmpq    %rsi, %rcx
            jge     12b

        movq    %r15, %rdx
        shlq    $3, %rdx
        addq    %rdx, %r8
        addq    %rdx, %r9
        addq    %rdx, %rax
        addq    %rdx, %rbp

        incq    %rdi
        movq    %r13, %rcx
        subq    $2, %rcx
        cmpq    %rdi, %rcx
        jge     11b

    ################################################################
    # Swap back to original pointers
    ################################################################
    xchgq   %r12, %rbx

    # Next time step
    decq    %r14
    jnz     .Ltstep_loop

.Lend:
    addq    $16, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size heat3d, .-heat3d
