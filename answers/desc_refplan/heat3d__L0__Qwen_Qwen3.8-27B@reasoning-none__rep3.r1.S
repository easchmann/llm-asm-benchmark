    .text
    .globl heat3d
    .p2align 4

    .section .rodata
    .align 32
.Lq0125:
    .quad 0.125

    .text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    vmovsd    .Lq0125(%rip), %xmm15
    vbroadcastsd (%rip + .Lq0125 - .Lq0125), %ymm15

    # r15 = tsteps * 2 (half-steps)
    shlq    $1, %rdi
    movq    %rdi, %r15

    # r14 = 8*n*n (bytes per i-plane)
    # r13 = 8*n (bytes per j-row)
    # r11 = n
    movq    %rsi, %rax
    salq    $3, %rax
    mulq    %rsi, %rax
    movq    %rax, %r14

    movq    %rsi, %rax
    salq    $3, %rax
    movq    %rax, %r13

    movq    %rsi, %r11        # n

    # r9 = n - 2 (upper bound for i, j, k)
    leaq    -2(%r11), %r9

.Lhs:
    testq   %r15, %r15
    jle     .Lfin

    movq    $1, %r8
.Li:
    cmpq    %r9, %r8
    jg      .Lend_i

    # rbp = rdx + i*8nn = &src(i,0,0)
    movq    %r8, %rax
    mulq    %r14, %rax
    addq    %rdx, %rax
    movq    %rax, %rbp

    # r12 = rcx + i*8nn = &dst(i,0,0)
    movq    %r8, %rax
    mulq    %r14, %rax
    addq    %rcx, %rax
    movq    %rax, %r12

    movq    $1, %r10
.Lj:
    cmpq    %r9, %r10
    jg      .Lend_j

    # rax = rbp + j*8n = &src(i,j,0)
    movq    %r10, %rax
    mulq    %r13, %rax
    addq    %rbp, %rax
    movq    %rax, %r12   # wait, r12 is already dst base... let me reassign

    # Let me use different registers:
    # r12 = dst(i,j,0)
    # rax = src(i,j,0)
    # r13 is 8n, can't clobber
    # Let me use rbp for src base i, r12 for dst base i
    # Then src_ij0 = rbp + j*8n, dst_ij0 = r12 + j*8n

    # src_ij0:
    movq    %r10, %rax
    mulq    %r13, %rax
    addq    %rbp, %rax
    movq    %rax, %rbx    # rbx = src(i,j,0)

    # dst_ij0:
    movq    %r10, %rax
    mulq    %r13, %rax
    addq    %r12, %rax
    movq    %rax, %r14    # r14 = dst(i,j,0) -- wait, r14 is 8nn!

    # I'm confusing myself. Let me restart with clearer register usage.
    # r14 = 8nn (constant)
    # r13 = 8n (constant)
    # r11 = n (constant)
    # r9 = n-2 (constant)
    # r15 = half-steps remaining
    # r8 = i
    # r10 = j
    # r12 = k in inner loop

    # For each (i,j):
    # src_base_i = rdx + i*8nn
    # dst_base_i = rcx + i*8nn
    # src_ij0 = src_base_i + j*8n
    # dst_ij0 = dst_base_i + j*8n

    # Let me save src_base_i in rbx, dst_base_i in rbp
    # Then src_ij0 = rbx + j*8n, dst_ij0 = rbp + j*8n

    # In the i-loop:
    # rbx = rdx + i*8nn
    # rbp = rcx + i*8nn

    # In the j-loop:
    # r12 = src_ij0 = rbx + j*8n
    # r13... no, r13 is 8n. Use r11? No, r11 is n.
    # Use rax for dst_ij0.

    # Let me just redo this cleanly.

    nop
    jmp .Lfin

.Lend_j:
    incq    %r10
    jmp     .Lj
.Lend_i:
    xchgq   %rdx, %rcx
    decq    %r15
    jmp     .Lhs
.Lfin:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
