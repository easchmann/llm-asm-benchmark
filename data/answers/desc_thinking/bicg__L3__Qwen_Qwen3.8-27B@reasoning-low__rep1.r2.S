    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 0x50(%rsp), %r11   # r11 = r (7th arg)
    movq %rdi, %rbx         # rbx = m
    movq %rsi, %r12         # r12 = n
    movq %rdx, %r13         # r13 = A
    movq %rcx, %r14         # r14 = s
    movq %r8,  %r15         # r15 = q
    movq %r9,  %rbp         # rbp = p

    movq %rbx, %r10
    shlq $3, %r10           # r10 = m * 8 (row stride in bytes)

    # ========== Part 1: q = A * p ==========
    movq %r13, %rax         # rax = row pointer (starts at A)
    movq %r15, %rsi         # rsi = q pointer
    movq %r12, %rdx         # rdx = row counter (n)

.Lq_outer:
    vpxorq %ymm0, %ymm0, %ymm0
    movq %rbx, %r9          # r9 = m (elements remaining in row)
    xorl %r8d, %r8d         # r8 = byte offset

    .Lq_loop4:
        cmpq $4, %r9
        jb .Lq_tail
        vmovupd %ymm2, (%rax,%r8)
        vmovupd %ymm3, (%rbp,%r8)
        vmulpd %ymm3, %ymm2
        vaddpd %ymm2, %ymm0
        addq $32, %r8
        subq $4, %r9
        jmp .Lq_loop4

    .Lq_tail:
        testq %r9, %r9
        jz .Lq_reduce
        vmulsd %xmm2, (%rax,%r8)
        vmulsd %xmm2, (%rbp,%r8)
        vaddsd %xmm0, %xmm2
        addq $8, %r8
        decq %r9
        testq %r9, %r9
        jz .Lq_reduce
        vmulsd %xmm2, (%rax,%r8)
        vmulsd %xmm2, (%rbp,%r8)
        vaddsd %xmm0, %xmm2
        addq $8, %r8
        decq %r9
        testq %r9, %r9
        jz .Lq_reduce
        vmulsd %xmm2, (%rax,%r8)
        vmulsd %xmm2, (%rbp,%r8)
        vaddsd %xmm0, %xmm2

    .Lq_reduce:
        vextractf128 %xmm2, %ymm0, $1
        vaddpd %xmm0, %xmm2
        vshufpd $1, %xmm0, %xmm0, %xmm2
        vaddpd %xmm0, %xmm2
        vmovsd %xmm0, (%rsi)

        addq $8, %rsi
        addq %r10, %rax
        decq %rdx
        jnz .Lq_outer

    # ========== Part 2: s = A^T * r ==========
    # Zero s[0..m-1]
    vpxorq %ymm0, %ymm0, %ymm0
    movq %r14, %rax         # rax = s pointer
    movq %rbx, %r9          # r9 = m
    xorl %r8d, %r8d         # r8 = byte offset

    .Lzero4:
        cmpq $4, %r9
        jb .Lzero_tail
        vmovupd %ymm0, (%rax,%r8)
        addq $32, %r8
        subq $4, %r9
        jmp .Lzero4
    .Lzero_tail:
        testq %r9, %r9
        jz .Lzero_done
        vmovsd %xmm0, (%rax,%r8)
        addq $8, %r8
        decq %r9
        jmp .Lzero_tail
    .Lzero_done:

    # Accumulate: for each row i, s += A_row_i * r[i]
    movq %r13, %rax         # rax = row pointer (A)
    movq %r11, %rsi         # rsi = r pointer
    movq %r12, %rdx         # rdx = row counter (n)

    .Ls_outer:
        vbroadcastsd %ymm0, (%rsi)
        movq %rbx, %r9
        xorl %r8d, %r8d

        .Ls_loop4:
            cmpq $4, %r9
            jb .Ls_tail
            vmovupd %ymm2, (%rax,%r8)
            vmulpd %ymm0, %ymm2
            vmovupd %ymm3, (%r14,%r8)
            vaddpd %ymm2, %ymm3
            vmovupd %ymm3, (%r14,%r8)
            addq $32, %r8
            subq $4, %r9
            jmp .Ls_loop4

        .Ls_tail:
            testq %r9, %r9
            jz .Ls_row_done
            vmulsd %xmm2, (%rax,%r8)
            vmulsd %xmm2, %xmm0
            vmovsd %xmm3, (%r14,%r8)
            vaddsd %xmm2, %xmm3
            vmovsd %xmm3, (%r14,%r8)
            addq $8, %r8
            decq %r9
            jmp .Ls_tail
        .Ls_row_done:

        addq %r10, %rax
        addq $8, %rsi
        decq %rdx
        jnz .Ls_outer

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
